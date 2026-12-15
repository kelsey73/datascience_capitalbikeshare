# RQ1: Station access by income

**Do lower-income neighborhoods in Washington, DC have fewer Capital Bikeshare stations and fewer bike lanes nearby?**

Itzu Lin, Rui Dong, Wenjie Deng · PPOL 6803 Data Science for Public Policy, Georgetown University

RQ1 web page (GitHub Pages): https://kelsey73.github.io/datascience_capitalbikeshare/rq1-income/

We build one row per 2020 census tract (n = 206). Each row combines the stations located inside the tract, the bike-lane miles clipped to the tract, and the tract's ACS median income and population. We then compare the measures across income quintiles and regress them on income while holding population density constant.

![Stations and bike lanes by income quintile](output/rq1_quintile_stations_lanes.png)

## Key findings

- **The lowest-income quintile (Q1) comes last on both measures:** 4.18 stations per 10,000 residents and 2.44 bike-lane miles per square mile.
- **Station access peaks in middle-income tracts** (Q3: 8.97 per 10k). In Q1, 27.5% of tracts have no station.
- **Bike-lane density rises with income,** from 2.44 lane miles per square mile in Q1 to 9.21 in Q4. In Q1, 22.5% of tracts have no lane miles.
- **Holding density constant,** income predicts total lane density (+0.27 lane mi/sq mi per $10k, p < 0.001, HC3). It does not predict stations per resident or separated-lane density.

## Folder structure

```
rq1-income/
├── README.md
├── run_all.R                    # runs R/01 to R/07 in order
├── index.qmd                    # source of the RQ1 web page
├── R/
│   ├── 01_load_data.R           # stations, tract boundaries (tigris), ACS (tidycensus), lanes
│   ├── 02_stations_by_tract.R   # spatial join of stations to tracts, per-capita rates
│   ├── 03_lanes_by_tract.R      # clip lanes to tracts, lane miles per square mile
│   ├── 04_income_quintiles.R    # quintile comparison tables
│   ├── 05_models.R              # three OLS models, plain and HC3
│   ├── 06_figures.R             # map and quintile bar charts
│   └── 07_save_outputs.R        # optional: write a rerun to output/rerun/
├── data/
│   ├── stations_dc_clean_2026-11-21.csv       # Capital Bikeshare stations, 877 system-wide
│   ├── osm_bike_lanes_2026-01-01.geojson      # OSM DC bike lanes, 3,761 segments
│   └── acs_2020_2024_dc_tracts_reference.csv  # team copy of ACS 2020–2024, for checking
├── output/
│   ├── rq1_tract_table_full_2026-12-03.csv    # 206 tracts × all derived variables
│   ├── rq1_quintile_summary_full_2026-12-03.csv
│   ├── rq1_regression_full_2026-12-03.txt     # three OLS models, HC3 SEs
│   ├── rq1_map_stations_per_10k.png
│   └── rq1_quintile_stations_lanes.png
└── slides/rq1_slides.pptx
```

## How to reproduce

1. Install the packages:
   ```r
   install.packages(c("tidyverse", "sf", "tigris", "tidycensus", "knitr",
                      "patchwork", "sandwich", "lmtest", "scales"))
   ```
2. Add a [Census API key](https://api.census.gov/data/key_signup.html) to `.Renviron` as `CENSUS_API_KEY=...`. Never commit the key.
3. From the repository root, run `source("rq1-income/run_all.R")`. From inside `rq1-income/`, run `source("run_all.R")` instead. To also save this run's tables and map to `output/rerun/`, set `write_rerun_outputs <- TRUE` in `run_all.R`.
4. To rebuild the web page, run `quarto render index.qmd` inside `rq1-income/`. The page reads the saved tables in `output/`, so it needs no API key.

## Data sources

| Source | Used for | Snapshot |
|---|---|---|
| [Capital Bikeshare Locations](https://opendata.dc.gov/datasets/DCGIS::capital-bikeshare-locations), DC Open Data (DCGIS) | station points, dock capacity, active flag | 2026-11-21 |
| OpenStreetMap (DC extract) | bike-lane lines, grouped separated / painted / shared | 2026-01-01 |
| American Community Survey 5-year, 2020–2024 | B19013_001 median household income, B01003_001 population | 2020–2024 |
| Census TIGER/Line 2020 tracts | tract polygons, land area | 2020 |

## Analytic decisions

- **Stations are counted by location, not by region label.** 424 active stations fall inside DC tracts. The operator's "Washington, DC" label covers only 402, because 24 stations labeled DCA-CABI are actually inside DC.
- **Active stations only.** Two DC stations were temporarily out of service at the snapshot. Counting them (426 stations) changes a few Q3/Q4 cells slightly and no conclusion.
- **Income quintiles are cut at the income quintile points** (group sizes 40/39/39/39/40). Nine tracts with no published median income are excluded from income analyses (n = 197).
- **Lane fragments under 1 m are dropped** after clipping to tracts. These slivers are boundary noise.
- **Inference uses HC3 robust standard errors.** Coefficients and R² match plain `lm()`; only the p-values differ.
- **Limitation:** both supply measures are snapshots. They describe the network as it stands now and cannot explain past ridership.
