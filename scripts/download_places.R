#!/usr/bin/env Rscript

library(tigris)
library(sf)
library(dplyr)

sf_use_s2(FALSE)

skip_states <- c("09", "23", "25", "33", "34", "36", "42", "44", "50")

download_places <- function(years, states = NULL) {
  states <- tigris::fips_codes |>
    filter(
      !is.na(state_code),
      as.integer(state_code) <= 72,
      !(state_code %in% skip_states)
    ) |>
    pull(state_code) |>
    unique()

  for (year in years) {
    all_places <- list()

    for (state in states) {
      places_data <- places(state = state, year = year, cb = FALSE)
      all_places[[state]] <- places_data
    }

    combined <- do.call(rbind, all_places)

    incorporated <- combined %>%
      filter(!grepl("CDP", NAMELSAD, useBytes = TRUE)) %>%
      merge_inactive_places() %>%
      transmute(
        geoid = GEOID,
        name = NAMELSAD,
        geo_type = paste0("place_", year)
      )

    testthat::expect_true(all(
      c("geoid", "name", "geo_type") %in% names(incorporated)
    ))

    output_file <- paste0("data/source/incorporated_places_", year, ".gpkg")
    st_write(incorporated, output_file, delete_dsn = TRUE)
    cat("Saved", nrow(incorporated), "places to", output_file, "\n")
  }
}

# C9 places are inactive or nonfunctioning, with no government. One touching a
# consolidated government's balance (C8) is the pre-merger city, which TIGER
# cuts out of the balance (Louisville KY, Tribune KS), so it is merged back
# into the balance; the rest are dropped and fall to their county.
merge_inactive_places <- function(places) {
  inactive <- places[places$CLASSFP == "C9", ]
  balance_rows <- which(places$CLASSFP == "C8")
  balance_hits <- st_intersects(inactive, places[balance_rows, ])
  testthat::expect_true(all(lengths(balance_hits) <= 1))

  for (i in which(lengths(balance_hits) == 1)) {
    row <- balance_rows[balance_hits[[i]]]
    merged <- st_union(st_geometry(places)[row], st_geometry(inactive)[i])
    st_geometry(places)[row] <- st_cast(merged, "MULTIPOLYGON")
  }
  places[places$CLASSFP != "C9", ]
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2023 else as.numeric(args)
  download_places(years)
}
