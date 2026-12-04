#!/usr/bin/env Rscript

library(sf)
library(dplyr)
library(stringr)
library(testthat)
library(tigris)

sf_use_s2(FALSE)

source("W:/arthur/R/functions/progress_map.R")

combine_jurisdictions <- function(years) {
  for (year in years) {
    files <- c(
      paste0("data/source/incorporated_places_", year, ".gpkg"),
      paste0("data/source/new_england_subdivisions_", year, ".gpkg"),
      paste0("data/source/mid_atlantic_municipalities_", year, ".gpkg"),
      paste0("data/source/counties_", year, ".gpkg")
    )

    if (!all(file.exists(files))) {
      cat("Missing ", paste(files[!file.exists(files)], collapse = ", "), "\n")
      next
    }

    cat("\n=== Building jurisdictions for", year, "===\n")

    # Read sources
    target_crs <- 4326
    
    munic_data <- lapply(files, function(path) {
      data <- st_read(path, quiet = TRUE) |> st_make_valid()
      
      transformed_data <- st_transform(data, target_crs)
      
      land_data <- transformed_data |> 
        mutate(chunk_id = ntile(row_number(), 10)) |> 
        group_split(chunk_id) |>
        progress_map(function(chunk) {
          land <- erase_water(chunk, area_threshold = 0.95, year = year)
          return(land)
        }) |>
        bind_rows()
      
      return(land_data)
    })
    
    
    inc_places <- munic_data[[1]] |> st_make_valid()
    ne_subdivs <- munic_data[[2]] |> st_make_valid()
    mid_atl_munis <- munic_data[[3]] |> st_make_valid()
    counties <- munic_data[[4]]  |> st_make_valid()

    for (shp in list(inc_places, ne_subdivs, mid_atl_munis, counties)) {
      expect_true(all(
        c("geoid", "name", "geom") %in% names(shp)
      ))
      expect_true(all(st_is_valid(shp$geom)))
    }

    # eliminate water area outside of national boundary
    # us <- suppressMessages(tigris::nation()) |>
    #   st_union() |>
    #   st_transform(target_crs)

    municipalities <- bind_rows(inc_places, ne_subdivs, mid_atl_munis) %>%
      arrange(geoid)  

    expect_equal(0, anyDuplicated(municipalities$geoid))

    cat("Municipalities:", nrow(municipalities), "features\n")

    # Build unincorporated county by subtracting union of municipality geometries
    muni_union <- sf::st_make_valid(municipalities) %>% sf::st_union()

    unincorporated_raw <- counties |>
      mutate(orig_area = as.numeric(st_area(geom))) |>
      st_difference(muni_union) |>
      st_make_valid()

    # Remove trivial remainders
    unincorporated <- unincorporated_raw |>
      mutate(diff_area = as.numeric(st_area(geom))) |>
      filter(diff_area / orig_area > 0.001) |>
      mutate(
        geoid = geoid,
        name = paste0("Unincorporated ", name),
        geo_type = paste0("unincorporated_county_", year),
        geom = geom,
        .keep = "none"
      )

    cat("Unincorporated counties:", nrow(unincorporated), "features\n")

    jurisdiction <- bind_rows(municipalities, unincorporated) |>
      # resolve minor artifacts cased by national join.
      st_difference() |>
      st_make_valid()

    # simplify to roughly 500k
    jurisdiction_500k <- st_simplify(jurisdiction, TRUE, dTolerance = 0.0005) |>
      st_make_valid()

    expect_false(
      anyNA(c(jurisdiction$geoid, jurisdiction$name, jurisdiction$geo_type))
    )

    expect_equal(0, anyDuplicated(jurisdiction$geoid))

    # Write outputs
    out_dir <- "data/tidy"
    muni_path <- file.path(out_dir, paste0("municipality_", year, ".gpkg"))
    uninc_path <- file.path(
      out_dir,
      paste0("unincorporated_county_", year, ".gpkg")
    )
    juris_path <- file.path(out_dir, paste0("jurisdiction_", year, ".gpkg"))
    juris_path_500k <- file.path(
      out_dir,
      paste0("jurisdiction_simplified_", year, ".gpkg")
    )

    st_write(municipalities, muni_path, delete_dsn = TRUE, quiet = TRUE)
    st_write(unincorporated, uninc_path, delete_dsn = TRUE, quiet = TRUE)
    st_write(jurisdiction, juris_path, delete_dsn = TRUE, quiet = TRUE)
    st_write(
      jurisdiction_500k,
      juris_path_500k,
      delete_dsn = TRUE,
      quiet = TRUE
    )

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
