#!/usr/bin/env Rscript

library(sf)
library(dplyr)
library(collapse)
library(arrow)
library(stringr)
library(data.table)

sf::sf_use_s2(FALSE)

#' Add population counts and area to jurisdiction files
#'
#' Loads block centroids and population counts, performs spatial join
#' to jurisdictions, aggregates by jurisdiction, and saves results.

add_population <- function(block_year = 2020) {
  if (!block_year %in% c(2010, 2020)) {
    stop("Block year must be 2010 or 2020")
  }

  # Load block centroids and counts
  block_xwalk <- update_blocks(block_year)

  # Find all jurisdiction years
  juris_cols <- grep(
    "^jurisdiction_\\d{4}_id$",
    names(block_xwalk),
    value = TRUE
  )

  juris_pop_list <- lapply(juris_cols, summarize_juris, df = block_xwalk)

  for (juris_pop in juris_pop_list) {
    update_juris_files(juris_pop)
  }

  cat("\n=== Complete! Updated", length(juris_cols), "jurisdiction years ===\n")
}

update_blocks <- function(block_year) {
  block_path <- file.path(
    "data",
    "tidy",
    paste0("xwalk_block_", block_year, "_jurisdiction.csv")
  )

  count_path <- file.path(
    "data",
    "source",
    paste0("block_counts_", block_year, ".parquet")
  )

  if (!all(file.exists(c(block_path, count_path)))) {
    stop(
      "Missing a block file. Run scripts/download_block_centroids.R first."
    )
  }
  blocks <- data.table::fread(block_path, colClasses = "character") |>
    # if already added, drop and re-add.
    dplyr::select(-dplyr::starts_with(c("pop")))

  counts <- arrow::read_parquet(count_path)

  # Join counts to blocks
  block_id_col <- paste0("block_", block_year, "_id")
  pop_col <- paste0("pop_", block_year)

  blocks_with_pop <- blocks |>
    collapse::join(counts, on = c(block_id_col), how = "l")

  blocks_with_pop[[pop_col]] <- collapse::replace_na(blocks_with_pop[[pop_col]])

  data.table::fwrite(blocks_with_pop, block_path)

  return(blocks_with_pop)
}


summarize_juris <- function(n, df) {
  sum_cols <- grep("pop", names(df), value = TRUE)
  juris_pop <- df |>
    collapse::fgroup_by(c(n)) |>
    collapse::fsummarise(dplyr::across(sum_cols, collapse::fsum)) |>
    collapse::fmutate(dplyr::across(sum_cols, collapse::replace_na)) |>
    dplyr::filter(!is.na(.data[[n]]), !.data[[n]] == "")

  return(juris_pop)
}

update_juris_files <- function(juris_pop) {
  juris_col <- names(juris_pop)[1]
  year <- stringr::str_extract(juris_col, "\\d{4}")

  update_file <- function(filename) {
    path <- file.path("data", "tidy", paste0(filename, "_", year, ".gpkg"))
    if (!file.exists(path)) {
      stop("Missing file:", path)
    }

    orig <- sf::st_read(path, quiet = TRUE) |>
      dplyr::select(-dplyr::starts_with("pop_"))
    testthat::expect_equal(sf::st_crs(orig)$epsg, 4326)
    update <- dplyr::left_join(orig, juris_pop, by = c("geoid" = juris_col)) |>
      dplyr::mutate(dplyr::across(
        dplyr::starts_with("pop_"),
        collapse::replace_na
      ))

    testthat::expect_equal(orig[["geoid"]], update[["geoid"]])
    testthat::expect_true(all(names(orig) %in% names(update)))
    testthat::expect_true(any(grepl("pop_", names(update))))

    sf::st_write(update, path, delete_dsn = TRUE, quiet = TRUE)

    cat("  Updated", path, "\n")
  }

  update_file("jurisdiction")
  update_file("jurisdiction_simplified")
  invisible(NULL)
}

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  block_year <- if (length(args) >= 1) as.integer(args[1]) else 2020L
  add_population(block_year)
}
