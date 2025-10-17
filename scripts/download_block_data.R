#!/usr/bin/env Rscript

library(sf)
library(dplyr)
library(tigris)
library(collapse)

# Download Census blocks by state and year.
# Note: Blocks set for decennial years (e.g., 2010, 2020).
download_blocks <- function(years) {
  options(tigris_use_cache = TRUE)

  for (year in years) {
    centroids <- lapply(states, function(state) {
      cat("Downloading blocks for state", state, "year", year, "...\n")

      states <- get_state_ids(year)
      # Retrieve statewide blocks in a single call
      blocks_state <- tigris::blocks(state = state, year = year)

      processed <- blocks_state |>
        dplyr::rename_with(~ gsub("\\d{2}$", "", .)) |>
        dplyr::transmute(
          geoid = GEOID,
          ALAND,
          AWATER,
          geometry = geometry
        )

      processed <- sf::st_centroid(processed) |> sf::st_transform(4326)

      processed <- processed |>
        dplyr::mutate(
          lon = sf::st_coordinates(geometry)[, 1],
          lat = sf::st_coordinates(geometry)[, 2]
        ) |>
        sf::st_drop_geometry()

      return(processed)
    })

    centroids <- dplyr::bind_rows(centroids)

    arrow::write_parquet(
      centroids,
      file.path(
        "data",
        "source",
        paste0("block_centroids_", year, ".parquet")
      )
    )
    cat("Saved", nrow(centroids), "block centroids")
  }
}

download_block_counts <- function(years) {
  cat("Downloading block counts...\n")

  states <- get_state_ids(year)

  for (year in years) {
    cat("  - ", year, "\n", sep = "")

    count_list <- list()

    for (state in states) {
      print(state)
      count_list[[state]] <- retry::retry(
        tidycensus::get_decennial(
          geography = "block",
          variables = c("P1_001N"),
          state = state,
          year = year,
          sumfile = "pl",
          output = "wide"
        ),
        when = "error",
        max_tries = 3
      )
    }

    counts <- collapse::rowbind(count_list) |>
      collapse::roworder(GEOID) |>
      collapse::fcompute(
        block_yr_id = GEOID,
        pop_yr = as.numeric(P1_001N)
      ) |>
      dplyr::rename_with(~ gsub("_yr", paste0("_", year), .))

    testthat::expect_equal(anyDuplicated(counts[[1]]), 0)
    testthat::expect_false(anyNA(counts[[1]]))
    testthat::expect_equal(nrow(counts), 8e6, tolerance = 0.05)

    arrow::write_parquet(
      counts,
      file.path(
        "data",
        "source",
        paste0("block_counts_", year, ".parquet")
      )
    )
    cat("Saved", nrow(counts), "block counts")
  }
}

get_state_ids <- function(year = 2020) {
  states <- tigris::fips_codes |>
    dplyr::filter(!is.na(state_code), as.integer(state_code) < 60) |>
    dplyr::pull(state_code) |>
    unique()

  return(states)
}


if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  years <- if (length(args) == 0) 2020 else as.numeric(args)
  download_blocks(years)
  download_block_counts(years)
}
