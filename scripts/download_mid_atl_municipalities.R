#!/usr/bin/env Rscript

library(tigris)
library(sf)
library(dplyr)
library(testthat)
library(glue)

mid_atl_ids <- c("34", "36", "42")

download_mid_atl_municipalities <- function(years) {
  for (year in years) {
    # Get NY places and subdivisions
    mid_atl_places <- list()

    for (state in mid_atl_ids) {
      places_data <- places(state = state, year = year, cb = FALSE)
      mid_atl_places[[state]] <- places_data
    }

    mid_atl_subdivisions <- list()

    for (state in mid_atl_ids) {
      subdivisions_data <- county_subdivisions(
        state = state,
        year = year,
        cb = FALSE
      )
      mid_atl_subdivisions[[state]] <- subdivisions_data
    }
    # Process incorporated places
    places_processed <- mid_atl_places %>%
      bind_rows() %>%
      # villages and Sherill in NY are subject to town jurisdictions
      filter(
        !grepl("CDP", NAMELSAD),
        !(substr(GEOID, 1, 2) == "36" & grepl("village", NAMELSAD)),
        !(substr(GEOID, 1, 2) == "36" & NAMELSAD == "Sherrill city")
      ) %>%
      transmute(
        geoid = GEOID,
        name = NAMELSAD,
        geo_type = paste0("place_", year)
      )

    # Process subdivisions
    subdivisions_processed <- mid_atl_subdivisions %>%
      bind_rows() %>%
      transmute(
        geoid = GEOID,
        name = NAMELSAD,
        geo_type = paste0("county_subdivision_", year)
      ) |>
      filter(
        (substr(geoid, 1, 2) == "36" & grepl("town$", name)) |
          grepl("township$", name)
      )

    # Combine
    combined <- rbind(places_processed, subdivisions_processed)

    testthat::expect_true(all(
      c("geoid", "name", "geo_type") %in% names(combined)
    ))

    testthat::expect_true(all(st_is_valid(combined$geometry)))

    expect_false(any(lengths(st_overlaps(combined$geometry))))

    output_file <- glue("data/source/mid_atlantic_municipalities_{year}.gpkg")
    st_write(combined, output_file, delete_dsn = TRUE)
    cat(
      "Saved",
      nrow(combined),
      "Mid Atlantic municipalities to",
      output_file,
      "\n"
    )
  }
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2023 else as.numeric(args)
  download_mid_atl_municipalities(years)
}
