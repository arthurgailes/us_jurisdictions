#!/usr/bin/env Rscript

library(tigris)
library(sf)
library(dplyr)

skip_states <- c("09", "23", "25", "33", "34", "36", "42", "44", "50")

download_places <- function(years, states = NULL) {
  states <- tigris::fips_codes |>
    filter(
      !is.na(state_code),
      as.integer(state_code) <= 72,
      !(state_code %in% skip_states)
    ) |>
    pull(state_code) |>
    unique()

  for (year in years) {
    all_places <- list()

    for (state in states) {
      places_data <- places(state = state, year = year, cb = FALSE)
      all_places[[state]] <- places_data
    }

    combined <- do.call(rbind, all_places)

    incorporated <- combined %>%
      filter(!grepl("CDP", NAMELSAD, useBytes = TRUE)) %>%
      transmute(
        geoid = GEOID,
        name = NAMELSAD,
        geo_type = paste0("place_", year)
      )

    testthat::expect_true(all(
      c("geoid", "name", "geo_type") %in% names(incorporated)
    ))

    output_file <- paste0("data/source/incorporated_places_", year, ".gpkg")
    st_write(incorporated, output_file, delete_dsn = TRUE)
    cat("Saved", nrow(incorporated), "places to", output_file, "\n")
  }
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2023 else as.numeric(args)
  download_places(years)
}
