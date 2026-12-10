#!/usr/bin/env Rscript

# Main script to download all jurisdiction data and create block crosswalks

source("scripts/download_places.R")
source("scripts/download_subdivisions.R")
source("scripts/download_mid_atl_municipalities.R")
source("scripts/download_counties.R")
source("scripts/combine_jurisdictions_v3.R")
source("scripts/download_block_data_v2.R")
source("scripts/xwalk_block_jurisdiction_v2.R")
source("scripts/add_population.R")

download_all_jurisdictions <- function(years, block_years = c(2010, 2020)) {
  if (!dir.exists("data")) {
    dir.create("data")
  }

  # Step 1: Download and combine jurisdiction boundaries
  cat("\n=== PHASE 1: Jurisdiction Boundaries ===\n")

  cat("Downloading incorporated places...\n")
  download_places(years)

  cat("Downloading New England subdivisions...\n")
  download_subdivisions(years)

  cat("Downloading NY municipalities...\n")
  download_mid_atl_municipalities(years)

  cat("Downloading unincorporated counties...\n")
  download_counties(years)

  cat("Combining all jurisdictions...\n")
  combine_jurisdictions_v3(years)

  # Step 2: Download block-level data (for decennial years only)
  cat("\n=== PHASE 2: Block-Level Data ===\n")

  for (block_year in block_years) {
    cat("\nProcessing block year:", block_year, "\n")

    cat("  - Downloading block centroids and counts...\n")
    download_blocks(block_year)
    download_block_counts(block_year)

    cat("  - Creating block-to-jurisdiction crosswalk...\n")
    xwalk_block_jurisdiction_v2(block_year)

    cat("  - Adding population counts to jurisdictions...\n")
    add_population(block_year)
  }

  cat("\n=== Complete! ===\n")
  cat("Processed", length(years), "jurisdiction years\n")
  cat("Processed", length(block_years), "block years\n")
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2023 else as.numeric(args)

  # Determine block years (only decennial census years)
  block_years <- unique(c(2010, 2020)[c(2010, 2020) <= max(years)])

  download_all_jurisdictions(years, block_years)
}
