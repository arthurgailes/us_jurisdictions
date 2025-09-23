#!/usr/bin/env Rscript

library(sf)
library(dplyr)

combine_jurisdictions <- function(years) {
  for (year in years) {
    files <- c(
      paste0("data/source/incorporated_places_", year, ".geojson"),
      paste0("data/source/new_england_subdivisions_", year, ".geojson"),
      paste0("data/source/ny_municipalities_", year, ".geojson"),
      paste0("data/source/unincorporated_counties_", year, ".geojson")
    )

    existing_files <- files[file.exists(files)]

    if (length(existing_files) == 0) {
      cat("No input files found for year", year, "\n")
      next
    }

    all_data <- lapply(existing_files, st_read)
    combined <- do.call(rbind, all_data)

    # Remove duplicates and sort
    final <- combined %>%
      distinct(geoid, .keep_all = TRUE) %>%
      arrange(geoid)

    output_file <- paste0("data/jurisdictions_", year, ".geojson")
    st_write(final, output_file, delete_dsn = TRUE)
    cat("Combined", nrow(final), "jurisdictions to", output_file, "\n")
  }
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2023 else as.numeric(args)
  combine_jurisdictions(years)
}
