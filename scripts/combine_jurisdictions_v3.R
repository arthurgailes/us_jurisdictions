#!/usr/bin/env Rscript

library(sf)
library(dplyr)
library(testthat)

sf_use_s2(FALSE)

# v3: jurisdictions are first built from legal TIGER boundaries, which extend
# into coastal water and the Great Lakes, and saved unclipped to
# data/intermed. The block crosswalk joins on those, so shoreline blocks keep
# their jurisdiction. The published files in data/tidy are the same layer
# clipped to the 1:500k Census shoreline; add_population.R then fills
# population by geoid, so neither block nor population allocation depends on
# the clip. v1 clipped to the 20m national outline before the join, which
# left shoreline blocks outside every jurisdiction.

# A remainder under 0.1% of its county's land is a boundary artifact
remainder_threshold <- 0.001

combine_jurisdictions_v3 <- function(years, workers = 1) {
  # One shoreline for every year: the coast barely moves, and a single
  # vintage keeps year-to-year boundary changes legal rather than cartographic
  land <- download_land(2020)
  dir.create(file.path("data", "intermed"), showWarnings = FALSE)

  if (workers == 1) {
    lapply(years, combine_jurisdiction_year, land = land)
  } else {
    # Years are independent and each is slow, so build them in parallel
    cluster <- parallel::makeCluster(min(workers, length(years)))
    on.exit(parallel::stopCluster(cluster), add = TRUE)
    parallel::clusterCall(cluster, setwd, getwd())
    parallel::clusterEvalQ(
      cluster,
      source("scripts/combine_jurisdictions_v3.R")
    )
    parallel::parLapplyLB(
      cluster,
      years,
      combine_jurisdiction_year,
      land = land
    )
  }
  invisible(years)
}

combine_jurisdiction_year <- function(year, land) {
  files <- c(
    places = file.path(
      "data", "source", paste0("incorporated_places_", year, ".gpkg")
    ),
    new_england = file.path(
      "data", "source", paste0("new_england_subdivisions_", year, ".gpkg")
    ),
    mid_atlantic = file.path(
      "data", "source", paste0("mid_atlantic_municipalities_", year, ".gpkg")
    ),
    counties = file.path("data", "source", paste0("counties_", year, ".gpkg"))
  )
  if (!all(file.exists(files))) {
    stop("Missing ", paste(files[!file.exists(files)], collapse = ", "))
  }

  cat("\n=== Building jurisdictions for", year, "===\n")

  sources <- lapply(files, function(path) {
    source_data <- st_read(path, quiet = TRUE)
    expect_true(all(c("geoid", "name", "geom") %in% names(source_data)))
    source_data |>
      # The other territories have no blocks in the crosswalk; v1's 20m
      # outline dropped them too, while keeping Puerto Rico
      filter(!substr(geoid, 1, 2) %in% c("60", "66", "69", "78")) |>
      st_make_valid() |>
      st_transform(4326)
  })

  # Every Puerto Rico place is statistical (zona urbana, comunidad), like a
  # CDP; the 78 municipios are the local governments, so each is one
  # municipality and PR has no unincorporated area
  is_pr_county <- startsWith(sources$counties$geoid, "72")
  pr_municipios <- sources$counties[is_pr_county, ] |>
    mutate(geo_type = paste0("municipio_", year))

  municipalities <- bind_rows(
    sources$places |> filter(!startsWith(geoid, "72")),
    sources$new_england,
    sources$mid_atlantic,
    pr_municipios
  ) |>
    arrange(geoid)
  expect_equal(0, anyDuplicated(municipalities$geoid))
  cat("Municipalities:", nrow(municipalities), "features\n")

  # Unincorporated county = county minus the union of municipalities
  muni_union <- st_union(municipalities)

  unincorporated_raw <- sources$counties[!is_pr_county, ] |>
    mutate(county_land_area = as.numeric(st_area(land_part(geom, land)))) |>
    st_difference(muni_union) |>
    st_make_valid()

  # Judged on land, so lake and ocean water left inside county lines is not
  # kept as an unincorporated area of its own
  unincorporated <- unincorporated_raw |>
    mutate(
      remainder_land_area = as.numeric(st_area(land_part(geom, land)))
    ) |>
    filter(remainder_land_area / county_land_area > remainder_threshold) |>
    mutate(
      name = paste0("Unincorporated ", name),
      geo_type = paste0("unincorporated_county_", year)
    ) |>
    select(geoid, name, geo_type)
  cat("Unincorporated counties:", nrow(unincorporated), "features\n")

  jurisdiction_unclipped <- bind_rows(municipalities, unincorporated) |>
    # Erase remaining overlaps so each point belongs to one jurisdiction
    st_difference() |>
    st_make_valid()

  expect_false(anyNA(c(
    jurisdiction_unclipped$geoid,
    jurisdiction_unclipped$name,
    jurisdiction_unclipped$geo_type
  )))
  expect_equal(0, anyDuplicated(jurisdiction_unclipped$geoid))

  jurisdiction <- clip_to_land(jurisdiction_unclipped, land)
  expect_false(any(st_is_empty(jurisdiction)))

  # simplify to roughly 500k
  jurisdiction_500k <- jurisdiction |>
    st_simplify(TRUE, dTolerance = 0.0005) |>
    st_make_valid()

  is_unincorporated <- startsWith(
    jurisdiction$geo_type,
    "unincorporated_county_"
  )

  outputs <- list(
    jurisdiction_unclipped = list(
      path = file.path(
        "data", "intermed", paste0("jurisdiction_unclipped_", year, ".gpkg")
      ),
      data = jurisdiction_unclipped
    ),
    municipality = list(
      path = file.path("data", "tidy", paste0("municipality_", year, ".gpkg")),
      data = jurisdiction[!is_unincorporated, ]
    ),
    unincorporated_county = list(
      path = file.path(
        "data", "tidy", paste0("unincorporated_county_", year, ".gpkg")
      ),
      data = jurisdiction[is_unincorporated, ]
    ),
    jurisdiction = list(
      path = file.path("data", "tidy", paste0("jurisdiction_", year, ".gpkg")),
      data = jurisdiction
    ),
    jurisdiction_simplified = list(
      path = file.path(
        "data", "tidy", paste0("jurisdiction_simplified_", year, ".gpkg")
      ),
      data = jurisdiction_500k
    )
  )
  for (output in outputs) {
    st_write(output$data, output$path, delete_dsn = TRUE, quiet = TRUE)
  }
  cat("Wrote", length(outputs), "files for", year, "\n")
  invisible(year)
}

download_land <- function(cb_year) {
  # The default tigris cache sits in the user profile on C:
  withr::local_options(tigris_use_cache = FALSE)
  states <- tigris::states(
    cb = TRUE,
    resolution = "500k",
    year = cb_year,
    progress_bar = FALSE
  )
  states |>
    st_transform(4326) |>
    st_make_valid() |>
    st_union()
}

# Land part of each geometry, in input order; empty where there is no land
land_part <- function(geom, land) {
  geom <- st_geometry(geom)
  # land first, so its large polygon is prepared once
  is_inside <- seq_along(geom) %in% st_covers(land, geom)[[1]]
  crosses_shore <- which(!is_inside)

  # st_intersection() returns only intersecting pairs; idx maps them back
  shore_pieces <- st_intersection(geom[crosses_shore], land)
  piece_rows <- crosses_shore[attr(shore_pieces, "idx")[, 1]]

  # Touching the shoreline also leaves lines and points; keep only area
  piece_type <- as.character(st_geometry_type(shore_pieces))
  is_area <- piece_type %in% c("POLYGON", "MULTIPOLYGON")
  for (i in which(piece_type == "GEOMETRYCOLLECTION")) {
    polygons <- st_collection_extract(shore_pieces[i], "POLYGON")
    if (length(polygons) > 0) {
      shore_pieces[i] <- st_union(polygons)
      is_area[i] <- TRUE
    }
  }

  land_geom <- geom
  land_geom[crosses_shore] <- st_sfc(
    rep(list(st_multipolygon()), length(crosses_shore)),
    crs = st_crs(geom)
  )
  clipped_rows <- piece_rows[is_area]
  land_geom[clipped_rows] <- st_make_valid(
    st_cast(shore_pieces[is_area], "MULTIPOLYGON")
  )
  land_geom
}

# Clips each jurisdiction to land, one row per input row in the same order.
# A jurisdiction with no land at 1:500k (a small island) keeps its unclipped
# shape, so the published files list every jurisdiction in the crosswalk.
clip_to_land <- function(jurisdiction, land) {
  land_geom <- land_part(jurisdiction, land)
  has_no_land <- st_is_empty(land_geom)
  land_geom[has_no_land] <- st_geometry(jurisdiction)[has_no_land]
  cat(
    "No land at 1:500k, kept unclipped:",
    paste(jurisdiction$name[has_no_land], collapse = "; "),
    "\n"
  )
  st_geometry(jurisdiction) <- land_geom
  jurisdiction
}

# Run only when executed as a script, not when sourced by main.R
if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  workers_arg <- grep("^--workers=", args, value = TRUE)
  workers <- if (length(workers_arg) > 0) {
    as.integer(sub("^--workers=", "", workers_arg))
  } else {
    1
  }
  years_arg <- setdiff(args, workers_arg)
  years <- if (length(years_arg) == 0) 2023 else as.numeric(years_arg)
  combine_jurisdictions_v3(years, workers = workers)
}
