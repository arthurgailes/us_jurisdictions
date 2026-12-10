#!/usr/bin/env Rscript

library(glue)
library(sf)
library(dplyr)
library(data.table)
library(testthat)

sf::sf_use_s2(FALSE)
# block_file_path(): where download_block_data_v2.R saves block polygons
source("scripts/download_block_data_v2.R")

# Build a block-to-jurisdiction crosswalk from full-resolution geometry.
# - Reads block polygons saved by scripts/download_block_data_v2.R
# - Reads full-resolution, unclipped jurisdictions
#   (data/intermed/jurisdiction_unclipped_<year>.gpkg)
# - Assigns each block to the jurisdiction holding the largest share of its
#   area; jurisdiction_<year>_share is that share of the block's total area
# - Writes data/tidy/xwalk_block_<block_year>_jurisdiction.csv (wide) and
#   data/tidy/xwalk_block_<block_year>_jurisdiction_split.csv (one row per
#   piece of each block split across jurisdictions)

# Blocks shrunk by ~1 m that fit inside one jurisdiction skip the exact area
# step; float slivers along shared edges would otherwise send most boundary
# blocks through it. Split status itself comes from the thresholds below.
shrink_degrees <- 1e-5
# A block is split when its second-largest jurisdiction piece exceeds 1% of
# its area; pieces under 0.1% are slivers and dropped from the split file.
split_threshold <- 0.01
sliver_threshold <- 0.001

xwalk_block_jurisdiction_v2 <- function(
  block_year = 2020,
  states = NULL,
  workers = 10,
  out_dir = file.path("data", "tidy"),
  resume = FALSE
) {
  # Unclipped legal boundaries, so shoreline blocks keep their jurisdiction
  juris_files <- list.files(
    file.path("data", "intermed"),
    pattern = "^jurisdiction_unclipped_\\d{4}\\.gpkg$",
    full.names = TRUE
  )
  if (!length(juris_files)) {
    stop("Missing jurisdiction files. Run combine_jurisdictions_v3.R first.")
  }
  juris_years <- as.integer(
    stringr::str_extract(basename(juris_files), "\\d{4}")
  )

  is_full_run <- is.null(states)
  if (is_full_run) {
    states <- list_block_states(block_year)
  }

  cat(
    "\n=== Building block-jurisdiction crosswalk using block year",
    block_year,
    "for",
    length(states),
    "states and",
    length(juris_files),
    "jurisdiction years ===\n"
  )

  # One file per finished step, so a failed run can restart with resume = TRUE
  checkpoint_dir <- file.path(
    "data",
    "intermed",
    glue("xwalk_block_{block_year}_states")
  )
  dir.create(checkpoint_dir, showWarnings = FALSE, recursive = TRUE)

  cluster <- parallel::makeCluster(workers)
  on.exit(parallel::stopCluster(cluster), add = TRUE)
  parallel::clusterEvalQ(cluster, sf::sf_use_s2(FALSE))
  parallel::clusterExport(
    cluster,
    c(
      "block_file_path",
      "prepare_state_blocks",
      "split_jurisdictions_by_state",
      "xwalk_state_year",
      "assign_blocks",
      "shrink_degrees",
      "split_threshold",
      "sliver_threshold"
    )
  )

  # Year-invariant block geometry, once per state
  parallel::parLapplyLB(
    cluster,
    states,
    prepare_state_blocks,
    block_year = block_year,
    checkpoint_dir = checkpoint_dir,
    resume = resume
  )
  # One read of each national GeoPackage instead of one scan per state
  parallel::clusterMap(
    cluster,
    split_jurisdictions_by_state,
    juris_file = juris_files,
    juris_year = juris_years,
    MoreArgs = list(
      states = states,
      checkpoint_dir = checkpoint_dir,
      resume = resume
    ),
    .scheduling = "dynamic"
  )

  # One task per state-year, so a state with complex boundaries does not
  # hold up the whole run
  state_order <- states[order(-file.size(block_file_path(states, block_year)))]
  tasks <- expand.grid(
    juris_year = juris_years,
    state = state_order,
    stringsAsFactors = FALSE
  )
  checkpoint_paths <- parallel::clusterMap(
    cluster,
    xwalk_state_year,
    state = tasks$state,
    juris_year = tasks$juris_year,
    MoreArgs = list(checkpoint_dir = checkpoint_dir, resume = resume),
    .scheduling = "dynamic"
  )
  task_results <- lapply(checkpoint_paths, readRDS)

  xwalk_long <- data.table::rbindlist(lapply(task_results, `[[`, "assigned"))
  split_pieces <- data.table::rbindlist(lapply(task_results, `[[`, "split"))
  unassigned_land <- data.table::rbindlist(
    lapply(task_results, `[[`, "unassigned_land")
  )

  # dcast: tidyr::pivot_wider is far slower on ~120M long rows
  xwalk <- data.table::dcast(
    xwalk_long,
    block_id ~ juris_year,
    value.var = c("jurisdiction_id", "share")
  )
  juris_years <- sort(juris_years)
  id_cols <- paste0("jurisdiction_", juris_years, "_id")
  share_cols <- paste0("jurisdiction_", juris_years, "_share")
  data.table::setnames(
    xwalk,
    c(paste0("jurisdiction_id_", juris_years), paste0("share_", juris_years)),
    c(id_cols, share_cols)
  )
  data.table::setcolorder(xwalk, c("block_id", id_cols, share_cols))
  data.table::setnames(xwalk, "block_id", paste0("block_", block_year, "_id"))

  split_pieces <- split_pieces |>
    select(block_id, jurisdiction_year = juris_year, jurisdiction_id, share) |>
    arrange(block_id, jurisdiction_year, desc(share)) |>
    rename_with(\(x) paste0("block_", block_year, "_id"), "block_id")

  # Basic checks
  expect_false(anyDuplicated(xwalk[[1]]) > 0)
  expect_false(anyNA(xwalk[[1]]))
  expect_lt(mean(is.na(as.matrix(xwalk[, ..id_cols]))), 0.01)
  if (is_full_run) {
    expect_gt(nrow(xwalk), 7e6)
    expect_lt(nrow(xwalk), 12e6)
  }
  # Blocks are drawn to nest in places of their own vintage, so splits in
  # the block year itself point to processing artifacts
  split_by_year <- split_pieces |>
    distinct(across(1), jurisdiction_year) |>
    count(jurisdiction_year, name = "split_blocks")
  cat("Split blocks by jurisdiction year:\n")
  print(as.data.frame(split_by_year))
  split_same_year <- sum(
    split_by_year$split_blocks[split_by_year$jurisdiction_year == block_year]
  )
  expect_lt(split_same_year / nrow(xwalk), 1e-3)
  # Jurisdictions are unclipped, so land blocks outside every one point to a
  # gap in the source boundaries
  cat("Unassigned blocks with land area, by jurisdiction year:\n")
  print(as.data.frame(
    unassigned_land[, .(blocks = sum(blocks)), by = juris_year][
      order(juris_year)
    ]
  ))

  dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
  out_path <- file.path(
    out_dir,
    glue("xwalk_block_{block_year}_jurisdiction.csv")
  )
  split_path <- file.path(
    out_dir,
    glue("xwalk_block_{block_year}_jurisdiction_split.csv")
  )
  fwrite(xwalk, out_path, quote = TRUE)
  fwrite(split_pieces, split_path, quote = TRUE)
  cat("Wrote ", nrow(xwalk), " rows to ", out_path, "\n", sep = "")
  cat("Wrote ", nrow(split_pieces), " rows to ", split_path, "\n", sep = "")

  invisible(list(xwalk = xwalk, split = split_pieces))
}

# States are whatever download_block_data_v2.R saved (get_state_ids() there)
list_block_states <- function(block_year) {
  block_dir <- dirname(block_file_path("00", block_year))
  file_pattern <- paste0("^blocks_", block_year, "_(\\d{2})\\.parquet$")
  block_files <- list.files(block_dir, pattern = file_pattern)
  if (!length(block_files)) {
    stop("Missing block polygons. Run download_block_data_v2.R first.")
  }
  sub(file_pattern, "\\1", block_files)
}

prepare_state_blocks <- function(state, block_year, checkpoint_dir, resume) {
  prep_path <- file.path(checkpoint_dir, paste0("blocks_", state, ".rds"))
  if (resume && file.exists(prep_path)) {
    return(prep_path)
  }

  blocks_raw <- arrow::read_parquet(
    block_file_path(state, block_year),
    col_select = c("geoid", "ALAND", "wkb")
  )
  blocks <- sf::st_sf(
    block_id = blocks_raw$geoid,
    has_land = blocks_raw$ALAND > 0,
    geometry = sf::st_as_sfc(
      structure(blocks_raw$wkb, class = "WKB"),
      crs = 4326
    )
  )
  blocks$block_area <- as.numeric(sf::st_area(blocks))
  blocks_shrunk <- suppressMessages(suppressWarnings(
    sf::st_buffer(sf::st_geometry(blocks), -shrink_degrees)
  ))
  blocks_point <- suppressMessages(suppressWarnings(
    sf::st_point_on_surface(sf::st_geometry(blocks))
  ))

  saveRDS(
    list(blocks = blocks, shrunk = blocks_shrunk, point = blocks_point),
    prep_path,
    compress = FALSE
  )
  prep_path
}

split_jurisdictions_by_state <- function(
  juris_file,
  juris_year,
  states,
  checkpoint_dir,
  resume
) {
  juris_paths <- file.path(
    checkpoint_dir,
    paste0("juris_", juris_year, "_", states, ".rds")
  )
  if (resume && all(file.exists(juris_paths))) {
    return(juris_paths)
  }

  layer <- sf::st_layers(juris_file)$name[1]
  juris <- sf::st_read(
    juris_file,
    query = paste0(
      "SELECT geoid AS jurisdiction_id, geom FROM \"", layer, "\""
    ),
    quiet = TRUE
  )
  # Jurisdictions never cross state lines; every geoid starts with state FIPS
  juris_state <- substr(juris$jurisdiction_id, 1, 2)
  for (i in seq_along(states)) {
    saveRDS(
      juris[juris_state == states[i], ],
      juris_paths[i],
      compress = FALSE
    )
  }
  juris_paths
}

xwalk_state_year <- function(state, juris_year, checkpoint_dir, resume) {
  result_path <- file.path(
    checkpoint_dir,
    paste0("result_", state, "_", juris_year, ".rds")
  )
  if (resume && file.exists(result_path)) {
    return(result_path)
  }

  prep <- readRDS(file.path(checkpoint_dir, paste0("blocks_", state, ".rds")))
  juris <- readRDS(
    file.path(checkpoint_dir, paste0("juris_", juris_year, "_", state, ".rds"))
  )
  result <- assign_blocks(prep$blocks, prep$shrunk, prep$point, juris)
  # mutate() rather than $<-, which fails on a state-year with no split blocks
  result$assigned <- dplyr::mutate(result$assigned, juris_year = juris_year)
  result$split <- dplyr::mutate(result$split, juris_year = juris_year)
  result$unassigned_land <- data.frame(
    juris_year = juris_year,
    blocks = sum(prep$blocks$has_land[
      prep$blocks$block_id %in% result$unassigned_ids
    ])
  )
  result$unassigned_ids <- NULL

  saveRDS(result, result_path, compress = FALSE)
  result_path
}

assign_blocks <- function(blocks, blocks_shrunk, blocks_point, juris) {
  point_hits <- suppressMessages(sf::st_intersects(blocks_point, juris))
  point_juris <- vapply(
    point_hits,
    \(hit) if (length(hit) > 0) hit[1] else NA_integer_,
    integer(1)
  )

  # Test each block only against the jurisdiction holding its interior
  # point, with the jurisdiction first so its large polygon is prepared once
  is_covered <- rep(FALSE, nrow(blocks))
  testable <- !is.na(point_juris) & !sf::st_is_empty(blocks_shrunk)
  juris_geom <- sf::st_geometry(juris)
  rows_by_juris <- split(which(testable), point_juris[testable])
  for (juris_row in names(rows_by_juris)) {
    block_rows <- rows_by_juris[[juris_row]]
    covered_hits <- suppressMessages(sf::st_covers(
      juris_geom[as.integer(juris_row)],
      blocks_shrunk[block_rows]
    ))
    is_covered[block_rows[covered_hits[[1]]]] <- TRUE
  }

  covered <- dplyr::tibble(
    block_id = blocks$block_id[is_covered],
    jurisdiction_id = juris$jurisdiction_id[point_juris[is_covered]],
    share = 1
  )

  # Exact area shares only where a block is not inside a single jurisdiction
  candidates <- blocks[!is_covered, c("block_id", "block_area")]
  pieces <- suppressMessages(suppressWarnings(
    sf::st_intersection(candidates, juris)
  ))
  pieces$share <- as.numeric(sf::st_area(pieces)) / pieces$block_area
  piece_shares <- pieces |>
    sf::st_drop_geometry() |>
    dplyr::summarise(
      share = sum(share),
      .by = c(block_id, jurisdiction_id)
    ) |>
    dplyr::arrange(block_id, dplyr::desc(share)) |>
    dplyr::mutate(
      piece_rank = dplyr::row_number(),
      second_share = dplyr::nth(share, 2, default = 0),
      .by = block_id
    )

  candidate_assigned <- piece_shares |>
    dplyr::filter(piece_rank == 1) |>
    dplyr::select(block_id, jurisdiction_id, share)

  # Blocks touching no jurisdiction: water beyond county lines, or gaps in
  # the source boundaries
  unassigned_ids <- setdiff(candidates$block_id, candidate_assigned$block_id)
  unassigned <- dplyr::tibble(
    block_id = unassigned_ids,
    jurisdiction_id = NA_character_,
    share = 0
  )

  split <- piece_shares |>
    dplyr::filter(
      second_share > split_threshold,
      share >= sliver_threshold
    ) |>
    dplyr::select(block_id, jurisdiction_id, share)

  assigned <- dplyr::bind_rows(covered, candidate_assigned, unassigned)
  assigned$share <- round(pmin(assigned$share, 1), 4)
  split$share <- round(split$share, 4)

  list(assigned = assigned, split = split, unassigned_ids = unassigned_ids)
}


# Run only when executed as a script; Rscript -e "source(...)" is also
# non-interactive, so !interactive() would start a full run on source()
if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  block_year <- if (length(args) == 0) 2020 else as.numeric(args[1])
  resume <- "--resume" %in% args
  xwalk_block_jurisdiction_v2(block_year, resume = resume)
}
