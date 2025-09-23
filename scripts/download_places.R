#!/usr/bin/env Rscript

library(tigris)
library(sf)
library(dplyr)

download_places <- function(years, states = NULL) {
  options(tigris_use_cache = TRUE)

  states <- tigris::fips_codes |>
    filter(!is.na(state_code) & as.integer(state_code) <= 72) |>
    pull(state_code) |>
    unique()

  for (year in years) {
    all_places <- list()

    for (state in states) {
      places_data <- places(state = state, year = year, cb = FALSE)
      all_places[[state]] <- places_data
    }

    combined <- do.call(rbind, all_places)

    # Filter out CDPs (like SQL: WHERE name NOT LIKE '%CDP%')
    incorporated <- combined %>%
      filter(!grepl("CDP", NAME)) %>%
      select(GEOID, NAME, geometry) %>%
      mutate(geoid = GEOID, name = NAME) %>%
      select(geoid, name, geometry)

    output_file <- paste0("data/source/incorporated_places_", year, ".geojson")
    st_write(incorporated, output_file, delete_dsn = TRUE)
    cat("Saved", nrow(incorporated), "places to", output_file, "\n")
  }
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2023 else as.numeric(args)
  download_places(years)
}
