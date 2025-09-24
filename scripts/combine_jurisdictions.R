#!/usr/bin/env Rscript

library(sf)
library(dplyr)
library(stringr)
library(testthat)

sf_use_s2(FALSE)


combine_jurisdictions <- function(years) {
  for (year in years) {
    files <- c(
      paste0("data/source/incorporated_places_", year, ".geojson"),
      paste0("data/source/new_england_subdivisions_", year, ".geojson"),
      paste0("data/source/ny_municipalities_", year, ".geojson"),
      paste0("data/source/counties_", year, ".geojson")
    )

    if (!all(file.exists(files))) {
      cat("Missing ", paste(files[!file.exists(files)], collapse = ", "), "\n")
      next
    }

    cat("\n=== Building jurisdictions for", year, "===\n")

    # Read sources
    inc_places <- st_read(files[1]) %>% st_make_valid()
    ne_subdivs <- st_read(files[2]) %>% st_make_valid()
    ny_munis <- st_read(files[3]) %>% st_make_valid()
    counties <- st_read(files[4]) %>% st_make_valid()

    target_crs <- 4326
    inc_places <- st_transform(inc_places, target_crs)
    ne_subdivs <- st_transform(ne_subdivs, target_crs)
    ny_munis <- st_transform(ny_munis, target_crs)
    counties <- st_transform(counties, target_crs)

    for (shp in list(inc_places, ne_subdivs, ny_munis, counties)) {
      expect_true(all(
        c("geoid", "name", "pct_land", "geometry") %in% names(shp)
      ))
    }

    municipalities <- bind_rows(inc_places, ne_subdivs, ny_munis) %>%
      arrange(geoid)

    expect_equal(0, anyDuplicated(municipalities$geoid))

    cat("Municipalities:", nrow(municipalities), "features\n")

    # Build unincorporated county by subtracting union of municipality geometries
    muni_union <- sf::st_union(municipalities)

    unincorporated_raw <- counties |>
      mutate(orig_area = as.numeric(st_area(geometry))) |>
      st_difference(muni_union) |>
      st_make_valid()

    # Remove trivial remainders
    # TODO - calculate pct_land for unincorporated counties
    unincorporated <- unincorporated_raw |>
      mutate(diff_area = as.numeric(st_area(geometry))) |>
      filter(diff_area / orig_area > 0.001) |>
      mutate(
        geoid = geoid,
        name = paste0("Unincorporated ", name),
        geo_type = paste0("unincorporated_county_", year),
        geometry = geometry,
        .keep = "none"
      )

    cat("Unincorporated counties:", nrow(unincorporated), "features\n")

    jurisdiction <- bind_rows(municipalities, unincorporated)

    expect_false(any(lengths(st_overlaps(jurisdiction)) > 0))

    expect_false(
      anyNA(c(jurisdiction$geoid, jurisdiction$name, jurisdiction$geo_type))
    )

    expect_equal(0, anyDuplicated(jurisdiction$geoid))

    # Write outputs
    muni_path <- file.path(
      "data/tidy",
      paste0("municipality_", year, ".geojson")
    )
    uninc_path <- file.path(
      "data/tidy",
      paste0("unincorporated_county_", year, ".geojson")
    )
    juris_path <- file.path(
      "data/tidy",
      paste0("jurisdiction_", year, ".geojson")
    )

    st_write(municipalities, muni_path, delete_dsn = TRUE, quiet = TRUE)
    st_write(unincorporated, uninc_path, delete_dsn = TRUE, quiet = TRUE)
    st_write(jurisdiction, juris_path, delete_dsn = TRUE, quiet = TRUE)

    cat(
      "Wrote:\n - ",
      muni_path,
      "\n - ",
      uninc_path,
      "\n - ",
      juris_path,
      "\n",
      sep = ""
    )
  }
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2023 else as.numeric(args)
  combine_jurisdictions(years)
}
