# U.S. Jurisdiction (Municipal + Unincorporated) Geospatial Data

This repository provides complete jurisdiction coverage for the United States, including incorporated municipalities and unincorporated county areas, with population counts from Census block-level data.

Census data for incorporated areas (cities/municipalities) and unincorporated county areas is scattered across several incomplete datasets. This repository provides a complete, non-overlapping jurisdiction coverage for the continental United States by combining incorporated places, county subdivisions, and unincorporated areas.

## Data Sources

**Jurisdiction Boundaries:**
- Municipalities
  - Incorporated Census Places (cities, towns, villages), except in New England
    - Excludes "Census Designated Places", which are unincorporated
    - Census places in New England exclude many municipalities
  - County Subdivisions in New England representing municipalities
  - In New York State, the combination of incorporated Census Places and county subdivisions
- Unincorporated county areas (all U.S. counties after subtracting municipal area)

**Population Data:**
- Census block centroids (2010, 2020 decennial census)
- Block-level population counts from decennial census PL 94-171 redistricting files
- Block-to-jurisdiction crosswalk via spatial join

The result, jurisdictions, approximate the main tax, zoning, and policing authority for every U.S. resident. Jurisdictions are provided for the most recent year of geographic data. Previous years can be calculated with the scripts in this repository, as below.

## Usage

```bash
# Download all data for 2025
Rscript scripts/main.R 2025

# Multiple years
Rscript scripts/main.R 2011 2012 2013 2014 2015 2016 2017 2018 2019 2020 2021 2022 2023 2024 2025
```

Or run interactively:
```r
source("scripts/main.R")
download_all_jurisdictions(2011:2025)
```

## How It Works

The pipeline runs in two phases:

**Phase 1: Jurisdiction Boundaries**
1. `download_places.R` - Incorporated places (excludes CDPs)
2. `download_subdivisions.R` - New England county subdivisions
3. `download_mid_atl_municipalities.R` - New York municipalities
4. `download_counties.R` - County boundaries
5. `combine_jurisdictions.R` - Merges all sources, creates unincorporated areas

**Phase 2: Block-Level Data** (for decennial census years: 2010, 2020)
6. `download_block_data.R` - Census block centroids and population counts
7. `xwalk_block_jurisdiction` - Spatial join creating block-to-jurisdiction crosswalk
8. `add_population.R` - Aggregates block population to jurisdictions

## Output

**Final files in `data/tidy/`:**
- `jurisdiction_YYYY.gpkg` - All jurisdictions combined with population
- `jurisdiction_simplified_YYYY.gpkg` - Simplified boundaries for spatial joins
- `municipality_YYYY.gpkg` - Incorporated places only
- `unincorporated_county_YYYY.gpkg` - Unincorporated areas only
- `xwalk_block_YYYY_jurisdiction.csv` - Block-to-jurisdiction crosswalk

**Source files in `data/source/`:**
- `incorporated_places_YYYY.gpkg`
- `new_england_subdivisions_YYYY.gpkg`
- `ny_municipalities_YYYY.gpkg`
- `counties_YYYY.gpkg`
- `block_centroids_YYYY.parquet` - Census block centroids (lat/lon)
- `block_counts_YYYY.parquet` - Block population counts

## Data Fields

**Jurisdiction files (.gpkg):**

| Field | Description |
|-------|-------------|
| `geoid` | Census GEOID |
| `name` | Jurisdiction name |
| `geo_type` | Jurisdiction type (incorporated_place, new_england_subdivision, unincorporated_county) |
| `pop_2010` | Population from 2010 Census blocks (if available) |
| `pop_2020` | Population from 2020 Census blocks (if available) |
| `geometry` | Boundaries (CRS 4326) |

**Block crosswalk files (.csv):**

| Field | Description |
|-------|-------------|
| `block_YYYY_id` | Census block GEOID |
| `jurisdiction_YYYY_id` | Jurisdiction GEOID for each year |
| `pop_YYYY` | Population count for block |

## Requirements

```r
install.packages(c(
  "tigris", "sf", "dplyr", "testthat", "stringr",
  "tidycensus", "arrow", "collapse", "data.table",
  "glue", "retry"
))
```

- R 3.3.0+
- About 2-3 GB disk space per year (jurisdictions + blocks)
- Census API key for `tidycensus` (set with `tidycensus::census_api_key()`)

## License

MIT License - see `LICENSE` file.