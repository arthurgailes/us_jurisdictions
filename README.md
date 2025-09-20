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

## Component Scripts

- `download_places.R` - Incorporated places (excludes CDPs)
- `download_subdivisions.R` - New England county subdivisions  
- `download_ny_municipalities.R` - NY places and subdivisions
- `download_unincorporated_counties.R` - County-level unincorporated areas
- `combine_jurisdictions.R` - Merge all jurisdiction types

```bash
# Run individual components
Rscript scripts/download_places.R 2023
```

## Output

All data saved as GeoJSON in `data/` directory:
- `jurisdictions_YYYY.geojson` - Combined final output
- Component files: `incorporated_places_YYYY.geojson`, etc.

## Data Structure

| Field | Description |
|-------|-------------|
| `geoid` | Census GEOID |
| `name` | Place/subdivision name |
| `geometry` | Spatial boundaries |

## Potential Issues

- **Network timeouts**: Large states may fail on slow connections
- **Memory limits**: Processing all states simultaneously may exceed RAM
- **Data availability**: Not all years available for all geographies
- **Inconsistent naming**: Place names may vary between years
- **Overlapping boundaries**: Some jurisdictions may have geographic overlaps
- **Missing data**: Small places occasionally missing from Census files

## Requirements

```r
install.packages(c("tigris", "sf", "dplyr"))
```

Requires R 3.3.0+, Git LFS for large files.