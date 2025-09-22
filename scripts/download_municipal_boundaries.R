#!/usr/bin/env Rscript

library(tigris)
library(sf)
library(dplyr)
library(readr)

download_municipal_boundaries <- function(years = 2023, output_dir = "data") {
  
  # Ensure output directory exists
  if (!dir.exists(output_dir)) {
    dir.create(output_dir, recursive = TRUE)
  }
  
  # Set tigris options
  options(tigris_use_cache = TRUE)
  
  for (year in years) {
    cat("Processing municipal boundaries for year:", year, "\n")
    
    # Initialize empty list to store data
    municipal_data <- list()
    
    # Get list of all states
    states_list <- tigris::fips_codes %>% 
      distinct(state_code, state_name) %>%
      filter(!is.na(state_code))
    
    cat("Downloading incorporated places (municipalities)...\n")
    # Download incorporated places for all states
    for (state_code in states_list$state_code) {
      tryCatch({
        cat("  Downloading places for state:", state_code, "\n")
        places_data <- places(state = state_code, year = year, cb = FALSE)
        
        if (nrow(places_data) > 0) {
          #   for incorporated places only (exclude CDPs)
          incorporated_places <- places_data %>%
            filter(LSAD %in% c("25", "43", "47", "53", "57", "62", "75", "76", "81")) %>%  # Incorporated place codes
            select(GEOID, NAME, LSAD, geometry) %>%
            mutate(
              geoid = GEOID,
              name = NAME,
              place_type = case_when(
                LSAD == "25" ~ "city",
                LSAD == "43" ~ "town", 
                LSAD == "47" ~ "town",
                LSAD == "53" ~ "city",
                LSAD == "57" ~ "borough",
                LSAD == "62" ~ "city",
                LSAD == "75" ~ "town",
                LSAD == "76" ~ "town",
                LSAD == "81" ~ "village",
                TRUE ~ "municipality"
              ),
              geo_type = paste0("incorporated_place_", year),
              state_code = substr(GEOID, 1, 2)
            ) %>%
            select(geoid, name, place_type, geo_type, state_code, geometry)
          
          if (nrow(incorporated_places) > 0) {
            municipal_data[[paste0("places_", state_code)]] <- incorporated_places
          }
        }
      }, error = function(e) {
        cat("Error downloading places for state", state_code, ":", e$message, "\n")
      })
    }
    
    cat("Downloading New England towns (county subdivisions)...\n")
    # Download county subdivisions for New England states where towns function as municipalities
    ne_states <- c("09", "23", "25", "33", "44", "50")  # CT, ME, MA, NH, RI, VT
    
    for (state_code in ne_states) {
      tryCatch({
        cat("  Downloading county subdivisions for state:", state_code, "\n")
        subdivisions_data <- county_subdivisions(state = state_code, year = year, cb = FALSE)
        
        if (nrow(subdivisions_data) > 0) {
          # Filter for active towns/cities (exclude inactive subdivisions)
          active_subdivisions <- subdivisions_data %>%
            filter(!is.na(NAME), NAME != "") %>%
            select(GEOID, NAME, geometry) %>%
            mutate(
              geoid = GEOID,
              name = NAME,
              place_type = "town",
              geo_type = paste0("county_subdivision_", year),
              state_code = substr(GEOID, 1, 2)
            ) %>%
            select(geoid, name, place_type, geo_type, state_code, geometry)
          
          if (nrow(active_subdivisions) > 0) {
            municipal_data[[paste0("subdivisions_", state_code)]] <- active_subdivisions
          }
        }
      }, error = function(e) {
        cat("Error downloading county subdivisions for state", state_code, ":", e$message, "\n")
      })
    }
    
    # Combine all municipal boundary data
    if (length(municipal_data) > 0) {
      cat("Combining municipal boundary data...\n")
      
      # Combine all datasets
      combined_municipalities <- do.call(rbind, municipal_data)
      
      # Remove duplicates based on geoid and ensure consistent structure
      combined_municipalities <- combined_municipalities %>%
        distinct(geoid, .keep_all = TRUE) %>%
        arrange(state_code, geoid)
      
      # Save as shapefile
      output_file <- file.path(output_dir, paste0("municipal_boundaries_", year, ".shp"))
      cat("Saving to:", output_file, "\n")
      
      st_write(combined_municipalities, output_file, delete_dsn = TRUE)
      
      # Also save as GeoJSON for easier inspection
      geojson_file <- file.path(output_dir, paste0("municipal_boundaries_", year, ".geojson"))
      st_write(combined_municipalities, geojson_file, delete_dsn = TRUE)
      
      # Create summary statistics
      summary_stats <- combined_municipalities %>%
        st_drop_geometry() %>%
        count(state_code, place_type, name = "count") %>%
        arrange(state_code, place_type)
      
      # Save summary
      summary_file <- file.path(output_dir, paste0("municipal_boundaries_", year, "_summary.csv"))
      write_csv(summary_stats, summary_file)
      
      cat("Year", year, "completed. Total municipalities:", nrow(combined_municipalities), "\n")
      print(summary_stats)
      
    } else {
      cat("No municipal boundary data downloaded for year", year, "\n")
    }
  }
  
  cat("Municipal boundaries download complete!\n")
}

# Main execution
if (!interactive()) {
  # Parse command line arguments
  args <- commandArgs(trailingOnly = TRUE)
  
  if (length(args) == 0) {
    # Default to current year
    years <- 2023
  } else if (length(args) == 1) {
    # Single year
    years <- as.numeric(args[1])
  } else if (length(args) == 2) {
    # Year range
    start_year <- as.numeric(args[1])
    end_year <- as.numeric(args[2])
    years <- start_year:end_year
  } else {
    # Multiple specific years
    years <- as.numeric(args)
  }
  
  cat("Processing years:", paste(years, collapse = ", "), "\n")
  download_municipal_boundaries(years = years)
}