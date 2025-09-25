# U.S. Jurisdiction Data Repository

Census data for incorporated areas (cities/municipalities) and unincorporated county areas is scattered across several incomplete datasets. This repository provides a complete, non-overlapping jurisdiction coverage for the continental United States by combining incorporated places, county subdivisions, and unincorporated areas.

Downloads U.S. jurisdiction boundaries from Census data using R and [tigris](https://github.com/walkerke/tigris). Produces complete coverage of the continental United States with no gaps or overlaps.

Uses the following Census datasets:
- Municipalities
  - Incorporated Census places (cities, towns, villages), except in New England
  - County Subdivisions in New England
  - New York incorporated places and county 
- Unincorporated county areas (all U.S. counties after subtracting municipal area)

## Usage

```bash
# Download all data for 2023
Rscript scripts/main.R 2023

# Multiple years
Rscript scripts/main.R 2020 2021 2022 2023
```

Or run interactively:
```r
source("scripts/main.R")
download_all_jurisdictions(2023)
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
- Git LFS for large files
- Several GB disk space per year

## License

MIT License - see `LICENSE` file.