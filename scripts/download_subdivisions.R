#!/usr/bin/env Rscript
#' In New England, county subdivisions are the equivalent listings for
#' incorporated places

library(tigris)
library(sf)
library(dplyr)

download_subdivisions <- function(
  years,
  states = c("09", "23", "25", "33", "44", "50")
) {
  options(tigris_use_cache = TRUE)

  for (year in years) {
    all_subdivisions <- list()

    for (state in states) {
      subdivisions_data <- county_subdivisions(
        state = state,
        year = year,
        cb = FALSE
      )
      all_subdivisions[[state]] <- subdivisions_data
    }

    combined <- do.call(rbind, all_subdivisions)

    processed <- combined %>%
      filter(!grepl("UT$", NAMELSAD), !grepl("00000$", GEOID)) %>%
      transmute(
        geoid = GEOID,
        name = NAMELSAD,
        pct_land = ALAND / (ALAND + AWATER),
        geo_type = paste0("county_subdivision_", year)
      )

    testthat::expect_true(all(
      c("geoid", "name", "pct_land", "geo_type") %in% names(processed)
    ))

    output_file <- paste0(
      "data/source/new_england_subdivisions_",
      year,
      ".gpkg"
    )
    st_write(processed, output_file, delete_dsn = TRUE)
    cat("Saved", nrow(processed), "subdivisions to", output_file, "\n")
  }
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2023 else as.numeric(args)
  download_subdivisions(years)
}
