# U.S. Jurisdiction Data Repository

R scripts to download U.S. jurisdiction boundaries using [tigris](https://github.com/walkerke/tigris).

## Usage

**Main script:** `main.R` - Downloads all jurisdiction data

```bash
# Download all data for 2023
Rscript scripts/main.R 2023

# Multiple years  
Rscript scripts/main.R 2020 2021 2022 2023
```

**Interactive::** You can also run this code interactively:

```r
source("scripts/main.R")
download_all_jurisdictions(2023)
```

## Component Scripts

- `download_places.R` - Incorporated places (excludes CDPs)
- `download_subdivisions.R` - New England county subdivisions  
- `download_ny_municipalities.R` - NY places and subdivisions
- `download_counties.R` - All counties (for unincorporated areas)
- `combine_jurisdictions.R` - Merge all jurisdiction types


## Output

All data saved as GeoJSON in `data/` directory:
- `jurisdictions_YYYY.gpkg` - Combined final output
- Component files: `incorporated_places_YYYY.gpkg`, etc.

## Data Structure

| Field | Description |
|-------|-------------|
| `geoid` | Census GEOID |
| `name` | Place/subdivision name |
| `geometry` | Spatial boundaries |

## Requirements

```r
install.packages(c("tigris", "sf", "dplyr", "testthat"))
```

Requires R 3.3.0+, Git LFS for large files.

## License

This project is licensed under the MIT License. See the `LICENSE` file for details.

## Future work
- Calculate pct_land for unincorporated counties
- Public a block-to-jurisdiction crosswalk