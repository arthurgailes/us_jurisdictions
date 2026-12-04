
tippecanoe -o "data/tidy/jurisdiction_2025.pmtiles" \
  --maximum-zoom=6 \
  --minimum-zoom=3 \
  --read-parallel \
  --coalesce-densest-as-needed \
  --extend-zooms-if-still-dropping \
  --simplify-only-low-zooms \
  --no-feature-limit \
  --force \
  --named-layer="jurisdictions_2025":"data/tidy/jurisdiction_2025.fgb"
