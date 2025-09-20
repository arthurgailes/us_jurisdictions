#!/usr/bin/env Rscript

library(tigris)
library(sf)
library(dplyr)

download_ny_municipalities <- function(years) {
  options(tigris_use_cache = TRUE)
  
  for (year in years) {
    # Get NY places and subdivisions
    ny_places <- places(state = "36", year = year, cb = FALSE)
    ny_subdivisions <- county_subdivisions(state = "36", year = year, cb = FALSE)
    
    # Process places
    places_processed <- ny_places %>%
      filter(!grepl("CDP", NAME)) %>%
      select(GEOID, NAME, geometry) %>%
      mutate(geoid = GEOID, name = NAME, geo_type = "place") %>%
      select(geoid, name, geo_type, geometry)
    
    # Process subdivisions
    subdivisions_processed <- ny_subdivisions %>%
      select(GEOID, NAME, geometry) %>%
      mutate(geoid = GEOID, name = NAME, geo_type = "county_subdivision") %>%
      select(geoid, name, geo_type, geometry)
    
    # Combine
    combined <- rbind(places_processed, subdivisions_processed)
    
    output_file <- paste0("data/ny_municipalities_", year, ".geojson")
    st_write(combined, output_file, delete_dsn = TRUE)
    cat("Saved", nrow(combined), "NY municipalities to", output_file, "\n")
  }
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2023 else as.numeric(args)
  download_ny_municipalities(years)
}