#!/usr/bin/env Rscript

library(sf)
library(dplyr)
library(stringr)
library(testthat)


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
    inc_places <- read_sf(files[1]) %>% st_make_valid()
    ne_subdivs <- read_sf(files[2]) %>% st_make_valid()
    ny_munis <- read_sf(files[3]) %>% st_make_valid()
    counties <- read_sf(files[4]) %>% st_make_valid()

    # Align CRS across layers (use counties' CRS as canonical)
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
    lapply(list(inc_places, ne_subdivs, ny_munis, counties), names)
    # Recreate municipality SQL logic in sf/dplyr
    # 1) Incorporated places excluding New England and NY
    ne_ny_fips <- c("09", "23", "25", "33", "36", "44", "50")
    muni_places <- inc_places %>%
      filter(!(substr(.data$geoid, 1, 2) %in% ne_ny_fips)) %>%
      mutate(geo_type = paste0("place_", year)) %>%
      select(
        dplyr::all_of(c("geoid", "name", "geo_type", "pct_land")),
        geometry
      )

    # 2) New England county subdivisions (exclude 'UT' suffix)
    muni_ne <- ne_subdivs %>%
      filter(
        substr(.data$geoid, 1, 2) %in% c("09", "23", "25", "33", "44", "50")
      ) %>%
      filter(!str_detect(.data$name, "UT$")) %>%
      mutate(geo_type = paste0("county_subdivision_", year)) %>%
      select(
        dplyr::all_of(c("geoid", "name", "geo_type", "pct_land")),
        geometry
      )

    # 3) New York municipalities from provided NY layer; ensure only NY
    muni_ny <- ny_munis %>%
      filter(substr(.data$geoid, 1, 2) == "36") %>%
      mutate(
        geo_type = ifelse(
          str_detect(.data$geo_type, "county_subdivision"),
          paste0("county_subdivision_", year),
          paste0("place_", year)
        )
      ) %>%
      select(
        dplyr::all_of(c("geoid", "name", "geo_type", "pct_land")),
        geometry
      )

    municipalities <- bind_rows(muni_places, muni_ne, muni_ny) %>%
      distinct(geoid, .keep_all = TRUE) %>%
      arrange(geoid)

    cat("Municipalities:", nrow(municipalities), "features\n")

    # Build unincorporated county by subtracting union of municipality geometries
    # Use unary union for robustness
    muni_union <- sf::st_unary_union(st_geometry(municipalities))

    # Ensure geometry column exists for difference operation
    counties <- counties %>% mutate(name = as.character(.data$name))

    # Difference and area filter (> 4000 m^2)
    # Compute area in an equal-area projection for the threshold
    area_crs <- 5070 # NAD83 / Conus Albers (good for conterminous US)
    diff_geoms <- st_difference(st_geometry(counties), muni_union)
    diff_sf <- st_set_geometry(counties, diff_geoms)

    # Some counties (e.g., NYC borough counties) may fully disappear; keep only those with area above threshold
    diff_area_m2 <- st_area(st_transform(diff_sf, area_crs))
    unincorporated <- diff_sf[
      as.numeric(diff_area_m2) > 4000,
      ,
      drop = FALSE
    ] %>%
      transmute(
        geoid = .data$geoid,
        name = paste0("Unincorporated ", .data$name),
        pct_land = .data$pct_land,
        geometry = geometry
      ) %>%
      mutate(geo_type = paste0("unincorporated_county_", year)) %>%
      select(
        dplyr::all_of(c("geoid", "name", "pct_land", "geo_type")),
        geometry
      )

    cat("Unincorporated counties:", nrow(unincorporated), "features\n")

    # Jurisdiction: union all with new geo_type labels
    municipalities_out <- municipalities %>%
      mutate(geo_type = paste0("municipality_", year)) %>%
      select(
        dplyr::all_of(c("geoid", "name", "pct_land", "geo_type")),
        geometry
      )

    jurisdiction <- bind_rows(municipalities_out, unincorporated)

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
