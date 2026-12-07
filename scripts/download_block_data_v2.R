#!/usr/bin/env Rscript

library(sf)
library(dplyr)
library(tigris)
library(collapse)

# Download Census blocks by state and year.
# Note: Blocks set for decennial years (e.g., 2010, 2020).
# Saves block polygons per state (see block_file_path(); geometry as WKB in
# EPSG:4326) and the national centroid file.
download_blocks <- function(years, workers = 6) {
  for (year in years) {
    states <- get_state_ids(year)
    dir.create(
      dirname(block_file_path(states[1], year)),
      showWarnings = FALSE,
      recursive = TRUE
    )

    cluster <- parallel::makeCluster(min(workers, length(states)))
    parallel::clusterExport(
      cluster,
      c("download_state_blocks", "block_file_path")
    )
    centroids <- parallel::parLapplyLB(
      cluster,
      states,
      download_state_blocks,
      year = year
    )
    parallel::stopCluster(cluster)

    centroids <- dplyr::bind_rows(centroids)

    arrow::write_parquet(
      centroids,
      file.path(
        "data",
        "source",
        paste0("block_centroids_", year, ".parquet")
      )
    )
    cat("Saved", nrow(centroids), "block centroids")
  }
}

block_file_path <- function(state, block_year) {
  file.path(
    "data",
    "source",
    paste0("blocks_", block_year),
    paste0("blocks_", block_year, "_", state, ".parquet")
  )
}

# Writes one state's polygons (skipped if already saved) and returns its
# centroids
download_state_blocks <- function(state, year) {
  # The default tigris cache sits in the user profile on C:
  options(tigris_use_cache = FALSE)
  polygon_path <- block_file_path(state, year)

  if (file.exists(polygon_path)) {
    polygons <- arrow::read_parquet(polygon_path)
    processed <- sf::st_sf(
      polygons[c("geoid", "ALAND", "AWATER")],
      geometry = sf::st_as_sfc(
        structure(polygons$wkb, class = "WKB"),
        crs = 4326
      )
    )
  } else {
    cat("Downloading blocks for state", state, "year", year, "...
")
    # Retrieve statewide blocks in a single call
    blocks_state <- tigris::blocks(
      state = state,
      year = year,
      progress_bar = FALSE
    )

    processed <- blocks_state |>
      dplyr::rename_with(\(x) gsub("\\d{2}$", "", x)) |>
      dplyr::transmute(geoid = GEOID, ALAND, AWATER) |>
      sf::st_transform(4326)

    polygons <- sf::st_drop_geometry(processed)
    polygons$wkb <- blob::new_blob(
      unclass(sf::st_as_binary(sf::st_geometry(processed)))
    )
    # Write to a temp name first so an interrupted download is never mistaken
    # for a finished state on the next run
    arrow::write_parquet(polygons, paste0(polygon_path, ".tmp"))
    file.rename(paste0(polygon_path, ".tmp"), polygon_path)
  }

  centroids <- sf::st_centroid(processed)
  centroid_coords <- sf::st_coordinates(centroids)

  centroids |>
    sf::st_drop_geometry() |>
    dplyr::mutate(
      lon = centroid_coords[, 1],
      lat = centroid_coords[, 2]
    )
}

download_block_counts <- function(years) {
  cat("Downloading block counts...\n")

  states <- get_state_ids(year)

  for (year in years) {
    cat("  - ", year, "\n", sep = "")

    count_list <- list()

    for (state in states) {
      print(state)
      count_list[[state]] <- retry::retry(
        tidycensus::get_decennial(
          geography = "block",
          variables = c("P1_001N"),
          state = state,
          year = year,
          sumfile = "pl",
          output = "wide"
        ),
        when = "error",
        max_tries = 3
      )
    }

    counts <- collapse::rowbind(count_list) |>
      collapse::roworder(GEOID) |>
      collapse::fcompute(
        block_yr_id = GEOID,
        pop_yr = as.numeric(P1_001N)
      ) |>
      dplyr::rename_with(~ gsub("_yr", paste0("_", year), .))

    testthat::expect_equal(anyDuplicated(counts[[1]]), 0)
    testthat::expect_false(anyNA(counts[[1]]))
    testthat::expect_equal(nrow(counts), 8e6, tolerance = 0.05)

    arrow::write_parquet(
      counts,
      file.path(
        "data",
        "source",
        paste0("block_counts_", year, ".parquet")
      )
    )
    cat("Saved", nrow(counts), "block counts")
  }
}

get_state_ids <- function(year = 2020) {
  tigris::fips_codes |>
    # Puerto Rico has jurisdictions in the pipeline; other territories do not
    dplyr::filter(
      !is.na(state_code),
      as.integer(state_code) < 60 | state_code == "72"
    ) |>
    dplyr::pull(state_code) |>
    unique()

  states
}


# Run only when executed as a script, not when sourced by main.R
if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2020 else as.numeric(args)
  download_blocks(years)
  download_block_counts(years)
}
