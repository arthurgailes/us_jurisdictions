#!/usr/bin/env Rscript

library(tigris)
library(sf)
library(dplyr)

download_counties <- function(years) {
  options(tigris_use_cache = TRUE)

  for (year in years) {
    counties_data <- counties(year = year, cb = FALSE)

    processed <- counties_data %>%
      transmute(
        geoid = GEOID,
        name = NAMELSAD,
        pct_land = ALAND / (ALAND + AWATER),
        geometry
      ) %>%
      filter(as.integer(geoid) < 72000)

    testthat::expect_true(all(
      c("geoid", "name", "pct_land") %in% names(processed)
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
