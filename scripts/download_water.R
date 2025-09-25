#!/usr/bin/env Rscript

library(tigris)
library(sf)
library(dplyr)
library(testthat)

#' Download latest national water (area water) and coastline into one GeoPackage
#'
#' This script downloads:
#' - National coastline (tigris::coastline)
#' - National area water by aggregating county-level area water (tigris::area_water)
#'
#' Notes:
#' - Only the latest year is downloaded (by leaving `year = NULL`, which uses
#'   the tigris default for the most recent available year).
#' - Outputs are written as two layers in a single GPKG at
#'   data/source/water_coastline_latest.gpkg
#'
download_water <- function(
  output_path = "data/source/water_coastline_latest.gpkg"
) {
  options(tigris_use_cache = TRUE)

  if (!dir.exists("data/source")) {
    dir.create("data/source", recursive = TRUE)
  }

  # Determine states if not provided (include states and territories with FIPS <= 72)
  states <- tigris::fips_codes |>
    filter(!is.na(state_code), as.integer(state_code) <= 72) |>
    pull(state_code) |>
    unique()

  cat("\n=== Downloading latest coastline ===\n")
  coast <- coastline() |> st_make_valid() |> st_transform(4326)

  expect_true(inherits(coast, "sf"))
  expect_true(nrow(coast) > 0)

  # Write coastline first; will create/replace the GPKG
  st_write(
    coast,
    output_path,
    layer = "coastline",
    delete_dsn = TRUE,
    quiet = TRUE
  )
  cat("Wrote coastline to", output_path, "(layer 'coastline')\n")

  # Download area water by county for all states, bind to national layer
  cat(
    "\n=== Downloading latest area water by county (this may take a while) ===\n"
  )

  national_water_list <- list()

  for (st in states) {
    cat("State:", st, "- fetching county list...\n")
    # Use counties() to get county FIPS codes for the state, for the latest year
    st_counties <- tryCatch(
      {
        counties(state = st)
      },
      error = function(e) {
        cat(
          "  Skipping state",
          st,
          "(could not fetch counties):",
          conditionMessage(e),
          "\n"
        )
        return(NULL)
      }
    )

    if (is.null(st_counties) || nrow(st_counties) == 0) {
      next
    }

    county_fps <- st_counties$COUNTYFP

    for (cfp in county_fps) {
      cat("  County FIPS:", cfp, "- downloading area water...\n")
      aw <- tryCatch(
        {
          area_water(state = st, county = cfp)
        },
        error = function(e) {
          cat(
            "    Skipping county",
            cfp,
            "(area_water error):",
            conditionMessage(e),
            "\n"
          )
          return(NULL)
        }
      )

      if (!is.null(aw) && nrow(aw) > 0) {
        national_water_list[[paste0(st, cfp)]] <- aw
      }
    }
  }

  if (length(national_water_list) == 0) {
    stop("No area water features were downloaded.")
  }

  cat("\nBinding national area water...\n")
  water_national <- do.call(rbind, national_water_list) |>
    st_make_valid() |>
    st_transform(4326)

  expect_true(inherits(water_national, "sf"))
  expect_true(nrow(water_national) > 0)

  # Append area_water layer into the same GPKG
  st_write(
    water_national,
    output_path,
    layer = "area_water",
    append = TRUE,
    quiet = TRUE
  )
  cat(
    "Wrote area water to",
    output_path,
    "(layer 'area_water'). Features:",
    nrow(water_national),
    "\n"
  )

  cat(
    "\nCompleted writing unified water + coastline GeoPackage:\n  - ",
    output_path,
    "\n",
    sep = ""
  )
}

if (!interactive()) {
  # Intentionally ignore any numeric 'year' args to always fetch the latest available.
  # Optionally accept a single argument for a custom output path.
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) >= 1 && nzchar(args[1])) {
    download_water(output_path = args[1])
  } else {
    download_water()
  }
}
