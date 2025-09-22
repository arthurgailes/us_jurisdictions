#!/usr/bin/env Rscript

# Main script to download all jurisdiction data

source("scripts/download_places.R")
source("scripts/download_subdivisions.R") 
source("scripts/download_ny_municipalities.R")
source("scripts/download_unincorporated_counties.R")
source("scripts/combine_jurisdictions.R")

download_all_jurisdictions <- function(years) {
  if (!dir.exists("data")) dir.create("data")
  
  cat("Downloading incorporated places...\n")
  download_places(years)
  
  cat("Downloading New England subdivisions...\n")
  download_subdivisions(years)
  
  cat("Downloading NY municipalities...\n")
  download_ny_municipalities(years)
  
  cat("Downloading unincorporated counties...\n")
  download_unincorporated_counties(years)
   
  cat("Combining all jurisdictions...\n")
  combine_jurisdictions(years)
  
  cat("Complete!\n")
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2023 else as.numeric(args)
  download_all_jurisdictions(years)
}