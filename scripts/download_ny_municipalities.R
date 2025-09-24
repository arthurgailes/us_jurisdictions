#!/usr/bin/env Rscript

library(tigris)
library(sf)
library(dplyr)

download_ny_municipalities <- function(years) {
  for (year in years) {
    # Get NY places and subdivisions
    ny_places <- places(state = "36", year = year, cb = FALSE)
    ny_subdivisions <- county_subdivisions(
      state = "36",
      year = year,
      cb = FALSE
    )

    # Process incorporated places
    places_processed <- ny_places %>%
      # villages and Sherill in NY are subject to town jurisdictions
      filter(
        !grepl("(CDP)|(village)", NAMELSAD) & NAMELSAD != 'Sherrill city'
      ) %>%
      transmute(
        geoid = GEOID,
        name = NAMELSAD,
        pct_land = ALAND / (ALAND + AWATER),
        geo_type = paste0("place_", year)
      )

    # Process subdivisions
    subdivisions_processed <- ny_subdivisions %>%
      transmute(
        geoid = GEOID,
        name = NAMELSAD,
        pct_land = ALAND / (ALAND + AWATER),
        geo_type = paste0("county_subdivision_", year)
      ) |>
      filter(grepl("town$", name))

    # Combine
    combined <- rbind(places_processed, subdivisions_processed)

    testthat::expect_true(all(
      c("geoid", "name", "pct_land", "geo_type") %in% names(combined)
    ))

    output_file <- paste0("data/source/ny_municipalities_", year, ".gpkg")
    st_write(combined, output_file, delete_dsn = TRUE)
    cat("Saved", nrow(combined), "NY municipalities to", output_file, "\n")
  }
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2023 else as.numeric(args)
  download_ny_municipalities(years)
}
