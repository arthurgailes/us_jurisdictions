#!/usr/bin/env Rscript

library(tigris)
library(sf)
library(dplyr)

download_counties <- function(years) {
  options(tigris_use_cache = TRUE)

  for (year in years) {
    counties_data <- counties(year = year)

    processed <- counties_data %>%
      transmute(
        geoid = GEOID,
        name = NAMELSAD,
        geometry
      ) %>%
      # Keep Puerto Rico: its municipios are its local governments
      filter(as.integer(geoid) < 73000)

    testthat::expect_true(all(
      c("geoid", "name") %in% names(processed)
    ))

    output_file <- paste0("data/source/counties_", year, ".gpkg")
    st_write(processed, output_file, delete_dsn = TRUE)
    cat("Saved", nrow(processed), "counties to", output_file, "\n")
  }
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2023 else as.numeric(args)
  download_counties(years)
}
