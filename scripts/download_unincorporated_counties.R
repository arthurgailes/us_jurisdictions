#!/usr/bin/env Rscript

library(tigris)
library(sf)
library(dplyr)

download_unincorporated_counties <- function(years) {
  options(tigris_use_cache = TRUE)
  
  for (year in years) {
    counties_data <- counties(year = year, cb = FALSE)
    
    processed <- counties_data %>%
      select(GEOID, NAME, geometry) %>%
      mutate(
        geoid = GEOID, 
        name = paste(NAME, "County (Unincorporated)")
      ) %>%
      select(geoid, name, geometry)
    
    output_file <- paste0("data/unincorporated_counties_", year, ".geojson")
    st_write(processed, output_file, delete_dsn = TRUE)
    cat("Saved", nrow(processed), "counties to", output_file, "\n")
  }
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2023 else as.numeric(args)
  download_unincorporated_counties(years)
}