# U.S. Jurisdiction (Municipal + Unincorporated) Geospatial Data

This repository provides complete jurisdiction coverage for the United States, including incorporated municipalities and unincorporated county areas, with population counts from Census block-level data.

Census data for incorporated areas (cities/municipalities) and unincorporated county areas is scattered across several incomplete datasets. This repository provides a complete, non-overlapping jurisdiction coverage for the 50 states, DC, and Puerto Rico by combining incorporated places, county subdivisions, Puerto Rico municipios, and unincorporated areas.

## Data Sources

**Jurisdiction Boundaries:**
- Municipalities
  - Incorporated Census Places (cities, towns, villages), outside New England, NY, NJ, PA, and Puerto Rico
    - Excludes "Census Designated Places", which are unincorporated
    - Excludes inactive places (Census class C9), which have no government. An inactive place inside a consolidated government is merged into that government's balance: for example, the former Louisville city (2148000) is part of Louisville/Jefferson County metro government (balance) (2148006), the ID ACS reports
  - County Subdivisions in New England representing municipalities
  - In New York, cities plus towns (villages, and the city of Sherrill, are part of their towns); in New Jersey and Pennsylvania, incorporated places plus townships
  - In Puerto Rico, the 78 municipios. Every Puerto Rico Census place is statistical (zona urbana, comunidad), so Puerto Rico has no unincorporated area
- Unincorporated county areas (all counties after subtracting municipal area)
- Published boundaries are clipped to the Census 1:500k shoreline

**Population Data:**
- Census block polygons (2020 decennial census)
- Block-level population counts from decennial census PL 94-171 redistricting files
- Block-to-jurisdiction crosswalk: each block goes to the jurisdiction holding the largest share of its area, using legal boundaries before the shoreline clip, so coastal blocks keep their jurisdiction

The result, jurisdictions, approximate the main tax, zoning, and policing authority for every U.S. resident. Jurisdictions are provided for the most recent year of geographic data. Previous years can be calculated with the scripts in this repository, as below.

## Usage

A ready-made download of all outputs is `product/export/US Jurisdictions Data AEI v2.zip` (built by `scripts/create_downloadable_zip_folder.py`).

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
1. `download_places.R` - Incorporated places (excludes CDPs and inactive places)
2. `download_subdivisions.R` - New England county subdivisions
3. `download_mid_atl_municipalities.R` - New York, New Jersey, and Pennsylvania municipalities
4. `download_counties.R` - County boundaries, including Puerto Rico municipios
5. `combine_jurisdictions_v3.R` - Merges all sources, creates unincorporated areas, saves unclipped boundaries to `data/intermed/` and shoreline-clipped boundaries to `data/tidy/`

**Phase 2: Block-Level Data** (2020 decennial census)
6. `download_block_data_v2.R` - Census block polygons and population counts
7. `xwalk_block_jurisdiction_v2.R` - Largest-area-share block-to-jurisdiction crosswalk
8. `add_population.R` - Aggregates block population to jurisdictions

**Optional:**
- `jurisdiction_tiles.sh` - Map tiles (`.pmtiles`) for the web map
- `create_downloadable_zip_folder.py` - Download zip in `product/export/`

## Output

**Final files in `data/tidy/`:**
- `jurisdiction_YYYY.gpkg` - All jurisdictions combined with population
- `jurisdiction_simplified_YYYY.gpkg` - Simplified boundaries for spatial joins
- `municipality_YYYY.gpkg` - Municipalities only, including Puerto Rico municipios
- `unincorporated_county_YYYY.gpkg` - Unincorporated areas only
- `xwalk_block_2020_jurisdiction.csv` - 2020 block-to-jurisdiction crosswalk for every year
- `xwalk_block_2020_jurisdiction_split.csv` - One row per piece of each block split across jurisdictions

**Source files in `data/source/`:**
- `incorporated_places_YYYY.gpkg`
- `new_england_subdivisions_YYYY.gpkg`
- `mid_atlantic_municipalities_YYYY.gpkg`
- `counties_YYYY.gpkg`
- Census block polygons and population counts (from `download_block_data_v2.R`)

## Data Fields

**Jurisdiction files (.gpkg):**

| Field | Description |
|-------|-------------|
| `geoid` | Census GEOID |
| `name` | Jurisdiction name |
| `geo_type` | Jurisdiction type and boundary year (`place_YYYY`, `county_subdivision_YYYY`, `municipio_YYYY`, `unincorporated_county_YYYY`) |
| `pop_2020` | Population from 2020 Census blocks |
| `geom` | Boundaries (CRS 4326) |

**Block crosswalk (`xwalk_block_2020_jurisdiction.csv`):**

| Field | Description |
|-------|-------------|
| `block_2020_id` | 2020 Census block GEOID |
| `jurisdiction_YYYY_id` | Jurisdiction GEOID holding the largest share of the block's area, for each boundary year 2011-2025 |
| `jurisdiction_YYYY_share` | That jurisdiction's share of the block's area |
| `pop_2020` | 2020 population of the block |

**Split blocks (`xwalk_block_2020_jurisdiction_split.csv`):** `block_2020_id`, `jurisdiction_year`, `jurisdiction_id`, `share`, one row per jurisdiction piece of each block whose second-largest piece is over 1% of its area.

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