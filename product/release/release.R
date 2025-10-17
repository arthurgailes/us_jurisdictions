#!/usr/bin/env Rscript

# Data preparation script for AEI blog post
# Processes 2025 jurisdiction data and saves analysis objects

pacman::p_load(sf, dplyr, ggplot2, tigris, scales, testthat)

# temp govt shutdown workaround
library(RPostgres)
source("R:/postgres/code/R/sql_connect.R")
con <- aei_sql_connect("user_arthur")


# Disable s2 to avoid geometry issues
sf_use_s2(FALSE)

# Load 2025 jurisdiction data
jurisdiction_2025 <- st_read(
  "data/tidy/jurisdiction_simplified_2025.gpkg",
  quiet = TRUE
)
# Check if population data exists
expect_true(any(grepl("^pop_", names(jurisdiction_2025))))

# Create jurisdiction summary table
jurisdiction_summary <- jurisdiction_2025 %>%
  st_drop_geometry() %>%
  mutate(
    type = case_when(
      grepl("place_", geo_type) ~
        "Incorporated Census Places (Municipalities Outside New England)",
      grepl("subdivision_", geo_type) ~
        "Incorporated County Subdivisions (New England Municipalities)",
      grepl("unincorporated_", geo_type) ~ "Unincorporated Counties",
      TRUE ~ "Other"
    )
  ) %>%
  count(type, name = "Count") %>%
  arrange(desc(Count))

# Create sample map data (Montgomery County, MD. subset)
# sample_county <- counties("24", cb = TRUE) |>
#   filter(GEOID == "24031") |>
#   st_transform(4326)

# temp govt workaround
sample_county <- st_read(
  con,
  query = "SELECT * FROM census_geo.county_2023 WHERE geoid = '24031'"
)

sample_juris_ids <- jurisdiction_2025 %>%
  st_centroid() %>%
  st_filter(sample_county) %>%
  pull(geoid)

sample_juris <- jurisdiction_2025 |> filter(geoid %in% sample_juris_ids)

# montgomery_places <- places("24", cb = TRUE) |>
#   st_transform(4326) |>
#   st_filter(sample_county, .predicate = st_within)

# temp govt workaround
montgomery_places <- st_read(
  con,
  query = "SELECT * FROM census_geo.place_2025 WHERE geoid ~ '^24'"
) |>
  st_filter(sample_county, .predicate = st_within)

# Create sample data table
sample_data <- jurisdiction_2025 %>%
  st_drop_geometry() %>%
  slice_sample(n = 10) %>%
  arrange(geoid) %>%
  select(geoid, name, geo_type)

# Create size analysis
# Calculate areas first, then drop geometry
jurisdiction_with_area <- jurisdiction_2025 %>%
  mutate(area_mi2 = as.numeric(st_area(.)) / 2589988.110336)

size_analysis <- jurisdiction_with_area %>%
  st_drop_geometry() %>%
  mutate(
    type = ifelse(
      grepl("unincorporated", geo_type),
      "Unincorporated",
      "Incorporated"
    )
  ) %>%
  group_by(type) %>%
  summarise(
    Count = n(),
    `Median Area (mi²)` = round(median(area_mi2), 1),
    `Total Area (mi²)` = round(sum(area_mi2), 0),
    .groups = "drop"
  )

# Create population tables (if population data exists)
if (has_pop) {
  # Get the most recent population column
  pop_cols <- grep("^pop_", names(jurisdiction_2025), value = TRUE)
  pop_col <- pop_cols[length(pop_cols)] # Use most recent
  pop_year <- gsub("pop_", "", pop_col)

  # Top 5 municipalities by population
  top_municipalities <- jurisdiction_2025 %>%
    st_drop_geometry() %>%
    filter(!grepl("unincorporated", geo_type)) %>%
    arrange(desc(.data[[pop_col]])) %>%
    slice_head(n = 5) %>%
    transmute(
      `Jurisdiction` = name,
      `Population` = paste0(
        scales::comma(round(.data[[pop_col]] / 10000) * 10000),
        ""
      )
    )

  # Top 5 unincorporated counties by population
  top_unincorporated <- jurisdiction_2025 %>%
    st_drop_geometry() %>%
    filter(grepl("unincorporated", geo_type)) %>%
    arrange(desc(.data[[pop_col]])) %>%
    slice_head(n = 5) %>%
    transmute(
      `Jurisdiction` = name,
      `Population` = paste0(
        scales::comma(round(.data[[pop_col]] / 10000) * 10000),
        ""
      )
    )

  # Total population by type
  population_totals <- jurisdiction_2025 %>%
    st_drop_geometry() %>%
    mutate(
      type = ifelse(
        grepl("unincorporated", geo_type),
        "Unincorporated Counties",
        "Municipalities"
      )
    ) %>%
    group_by(type) %>%
    summarise(
      `Total Population` = scales::comma(sum(.data[[pop_col]], na.rm = TRUE)),
      `Share of U.S. Population` = paste0(
        round(
          100 *
            sum(.data[[pop_col]], na.rm = TRUE) /
            sum(jurisdiction_2025[[pop_col]], na.rm = TRUE),
          1
        ),
        "%"
      ),
      .groups = "drop"
    ) %>%
    rename(`Jurisdiction Type` = type)
} else {
  top_municipalities <- NULL
  top_unincorporated <- NULL
  population_totals <- NULL
  pop_year <- NULL
}

# Save all objects needed for the blog post
save(
  jurisdiction_summary,
  montgomery_places,
  sample_juris,
  sample_data,
  sample_county,
  size_analysis,
  top_municipalities,
  top_unincorporated,
  population_totals,
  pop_year,
  file = "product/release/release.RData"
)

cat("Data preparation complete. Saved objects to release.RData\n")
