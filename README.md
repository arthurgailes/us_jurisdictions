# U.S. Jurisdiction (Municipal + Unincorporated) Geospatial Data

This repository provides a complete and non-overlappy jurisdiction coverage for the United States, including incorporated municipalities and unincorporated county areas.

Census data for incorporated areas (cities/municipalities) and unincorporated county areas is scattered across several incomplete datasets. This repository provides a complete, non-overlapping jurisdiction coverage for the continental United States by combining incorporated places, county subdivisions, and unincorporated areas.

Uses the following Census datasets:
- Municipalities
  - Incorporated Census Places (cities, towns, villages), except in New England
    - Excludes "Census Designated Places", which are unincorporated
    - Census places in New England exclude many  municipalities
  - County Subdivisions in New England representing municipalities
  - In New York State,  the combination of incorporated Census Places and county subdivisions
- Unincorporated county areas (all U.S. counties after subtracting municipal area)

The result, jurisdictions, approximate the main tax, zoning, and policing authority for every U.S. resident. Jurisdictions are provided for the most recent year of geographic data. Previous years can be calculated with the scripts in this repository, as below.

## Usage

```bash
# Download all data for 2025
Rscript scripts/main.R 2025

# Multiple years
Rscript scripts/main.R 2023 2024 2025
```

Or run interactively:
```r
source("scripts/main.R")
download_all_jurisdictions(2025)
```

## How It Works

Downloads data from Census via tigris, then combines into unified jurisdictions:

1. `download_places.R` - Incorporated places
2. `download_subdivisions.R` - New England subdivisions
3. `download_ny_municipalities.R` - New York municipalities
4. `download_counties.R` - County boundaries
5. `combine_jurisdictions.R` - Merges all sources, creates unincorporated areas

## Output

Final files in `data/tidy/`:
- `jurisdiction_YYYY.gpkg` - All jurisdictions combined
- `municipality_YYYY.gpkg` - Incorporated places only
- `unincorporated_county_YYYY.gpkg` - Unincorporated areas only

Source files in `data/source/`:
- `incorporated_places_YYYY.gpkg`
- `new_england_subdivisions_YYYY.gpkg`
- `ny_municipalities_YYYY.gpkg`
- `counties_YYYY.gpkg`

## Data Fields

| Field | Description |
|-------|-------------|
| `geoid` | Census GEOID |
| `name` | Jurisdiction name |
| `geo_type` | Jurisdiction type |
| `geometry` | Boundaries (CRS 4326) |

## Requirements

```r
install.packages(c("tigris", "sf", "dplyr", "testthat", "stringr"))
```

- R 3.3.0+
- About 1 GB disk space per year

## License

MIT License - see `LICENSE` file.