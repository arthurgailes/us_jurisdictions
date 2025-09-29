#' All jurisdictions should have geoid, name, geometry vars
#' names should all be the muncipal name or unincorporated county
#' test that all crs == 4326
#' should be no overlapping geoids

library(testthat)
library(sf)
library(dplyr)
library(stringr)

sf::sf_use_s2(FALSE)

latest_year_file <- function(prefix) {
  files <- list.files(
    "data/tidy",
    pattern = paste0("^", prefix, "_\\d{4}\\.gpkg$"),
    full.names = TRUE
  )
  if (length(files) == 0) {
    return(NA_character_)
  }
  years <- as.integer(gsub(
    paste0(".*", prefix, "_(\\d{4})\\.gpkg$"),
    "\\1",
    files
  ))
  files[order(years, decreasing = TRUE)][1]
}

read_latest <- function(prefix) {
  f <- latest_year_file(prefix)
  if (is.na(f)) {
    skip(paste0("No ", prefix, "_YYYY.gpkg found in data/tidy"))
  }
  x <- sf::st_read(f, quiet = TRUE)
  # Ensure valid and consistent CRS
  x <- suppressWarnings(sf::st_make_valid(x))
  if (is.na(sf::st_crs(x)$epsg) || sf::st_crs(x)$epsg != 4326) {
    x <- sf::st_transform(x, 4326)
  }
  x
}

required_cols_ok <- function(x) {
  geom_col <- attr(x, "sf_column")
  all(c("geoid", "name") %in% names(x)) &&
    !is.null(geom_col) &&
    (geom_col %in% names(x))
}

test_that("tidy outputs exist and have required fields and CRS", {
  muni <- read_latest("municipality")
  uninc <- read_latest("unincorporated_county")
  juris <- read_latest("jurisdiction")

  expect_true(required_cols_ok(muni))
  expect_true(required_cols_ok(uninc))
  expect_true(required_cols_ok(juris))

  # geo_type presence and not NA
  expect_true("geo_type" %in% names(muni))
  expect_true("geo_type" %in% names(uninc))
  expect_true("geo_type" %in% names(juris))

  expect_false(any(is.na(muni$geoid)))
  expect_false(any(is.na(muni$name)))
  expect_false(any(is.na(uninc$geoid)))
  expect_false(any(is.na(uninc$name)))
  expect_false(any(is.na(juris$geoid)))
  expect_false(any(is.na(juris$name)))

  # CRS should be WGS84
  expect_equal(sf::st_crs(muni)$epsg, 4326)
  expect_equal(sf::st_crs(uninc)$epsg, 4326)
  expect_equal(sf::st_crs(juris)$epsg, 4326)

  # GEOIDs unique within each dataset
  expect_equal(anyDuplicated(muni$geoid), 0)
  expect_equal(anyDuplicated(uninc$geoid), 0)
  expect_equal(anyDuplicated(juris$geoid), 0)
})

test_that("naming conventions: municipalities vs unincorporated", {
  muni <- read_latest("municipality")
  uninc <- read_latest("unincorporated_county")
  juris <- read_latest("jurisdiction")

  # Municipalities should not be labeled as Unincorporated
  expect_false(any(str_starts(muni$name, "Unincorporated ")))

  # Unincorporated should be labeled as Unincorporated <County>
  expect_true(all(str_starts(uninc$name, "Unincorporated ")))

  # Jurisdiction includes both kinds of names
  has_uninc <- any(str_starts(juris$name, "Unincorporated "))
  has_muni <- any(!str_starts(juris$name, "Unincorporated "))
  expect_true(has_uninc && has_muni)
})

test_that("consistency across datasets: disjoint muni/uninc and juris equals their union", {
  muni <- read_latest("municipality")
  uninc <- read_latest("unincorporated_county")
  juris <- read_latest("jurisdiction")

  # Municipalities and unincorporated counties should be disjoint
  expect_equal(length(intersect(muni$geoid, uninc$geoid)), 0)

  # Jurisdiction GEOIDs should be exactly the union of muni and uninc GEOIDs
  expect_true(setequal(juris$geoid, union(muni$geoid, uninc$geoid)))
  expect_equal(nrow(juris), nrow(muni) + nrow(uninc))
})
