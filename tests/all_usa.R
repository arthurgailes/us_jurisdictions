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
  # Find all jurisdiction files and loop over years
  files <- list.files(
    "data/tidy",
    pattern = "^jurisdiction_.*\\.gpkg$",
    full.names = TRUE
  )
  if (length(files) == 0) {
    skip("No jurisdiction_YYYY.gpkg found in data/tidy")
  }

  for (file in files) {
    cat("Processing", file, "\n")
    # Read jurisdictions and ensure CRS
    jurisdiction <- sf::st_read(file, quiet = TRUE)

    expect_equal(st_crs(jurisdiction)$epsg, 4326)
    expect_true(all(st_is_valid(jurisdiction)))

    # Build CONUS polygon from states, excluding PR (72), AK (02), HI (15), and territories (>56)
    us <- nation() |> st_transform(4326)

    # Use an equal-area CRS for area calculations (US National Atlas Equal Area)
    ea_crs <- 2163
    us_ea <- sf::st_transform(us, ea_crs)
    j_ea <- sf::st_transform(jurisdiction, ea_crs)

    us_area <- as.numeric(sf::st_area(us_ea))
    covered_area <- sum(as.numeric(sf::st_area(j_ea)), na.rm = TRUE)
    uncovered_prop <- (us_area - covered_area) / us_area

    expect_false(is.na(uncovered_prop))
    expect_lt(uncovered_prop, 0.01)
  }
})
