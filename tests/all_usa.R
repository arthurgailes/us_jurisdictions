#' test that jurisdiction output covers all (or vast majority) of continental US
#' area.
#'
#' DL states from tigris
#' union jurisdictions
#' st_sym_difference(usa, jurisdictions)
#' remaining area should be < 1% of us area
#' need to filter out Puerto Rico before difference
#'

library(testthat)
library(sf)
library(dplyr)
library(tigris)

sf::sf_use_s2(FALSE)

test_that("jurisdiction coverage leaves <1% of USA (excluding PR) uncovered", {
  # Find the most recent jurisdiction file
  files <- list.files(
    "data/tidy",
    pattern = "^jurisdiction_\\d{4}\\.gpkg$",
    full.names = TRUE
  )
  if (length(files) == 0) {
    skip("No jurisdiction_YYYY.gpkg found in data/tidy")
  }

  years <- as.integer(gsub(".*jurisdiction_(\\d{4})\\.gpkg$", "\\1", files))
  files <- files[order(years, decreasing = TRUE)][1]
  year <- as.integer(gsub(".*jurisdiction_(\\d{4})\\.gpkg$", "\\1", files))

  # Read jurisdictions and ensure CRS
  jurisdiction <- sf::st_read(files, quiet = TRUE) |> sf::st_make_valid()
  target_crs <- 4326
  if (
    is.na(sf::st_crs(jurisdiction)$epsg) ||
      sf::st_crs(jurisdiction)$epsg != target_crs
  ) {
    jurisdiction <- sf::st_transform(jurisdiction, target_crs)
  }
  j_union <- sf::st_union(jurisdiction)

  states_sf <- tigris::nation()

  # Clean geometry artifacts
  j_union <- suppressWarnings(sf::st_make_valid(j_union))

  # Use an equal-area CRS for area calculations (US National Atlas Equal Area)
  ea_crs <- 2163
  us_ea <- sf::st_transform(us, ea_crs)
  j_in_us_ea <- sf::st_transform(j_in_us, ea_crs)

  us_area <- as.numeric(sf::st_area(us_ea))
  uncovered <- suppressWarnings(sf::st_difference(us_ea, j_in_us_ea))
  uncovered_area <- as.numeric(sf::st_area(uncovered))
  uncovered_prop <- if (is.finite(uncovered_area) && us_area > 0) {
    uncovered_area / us_area
  } else {
    NA_real_
  }

  expect_false(is.na(uncovered_prop))
  expect_lt(uncovered_prop, 0.01)
})
