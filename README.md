# Who Does Capital Bikeshare Reach?

**PPOL 6803 Data Science for Public Policy · Georgetown University · Final Project**
Itzu Lin, Rui Dong, Wenjie Deng

This repository holds the code, data and results for our two research questions about Capital Bikeshare (CaBi) in Washington, DC. Each question has its own folder with its own `run_all.R`.

| | Research question | Folder | Web page |
|---|---|---|---|
| RQ1 | Do lower-income neighborhoods have fewer CaBi stations and fewer bike lanes nearby? | [`rq1-income/`](rq1-income/) | [RQ1 page](https://kelsey73.github.io/datascience_capitalbikeshare/rq1-income/) |
| RQ2 | How many CaBi stations will be allocated in 2027 within high-density census tracts? | [`rq2-cabi/`](rq2-cabi/) | |

Project proposal: [`proposal.html`](proposal.html)

## AI Disclosure

We used AI tools to assist with coding, debugging, organizing the repository, and drafting documentation. All analysis and results were reviewed and verified by our team.

---

## RQ1: Station access by income

**Research question.** Do lower-income neighborhoods in DC have fewer Capital Bikeshare stations and fewer bike lanes nearby?

**Answer.** Yes. The lowest-income fifth of DC census tracts (Q1) comes last on both measures: **4.18 stations per 10,000 residents** and **2.44 bike-lane miles per square mile**. Station access peaks in middle-income tracts (Q3: 8.97 per 10,000). Bike-lane density rises with income up to Q4 (9.21). After holding population density constant, income still predicts total bike-lane density, but not stations per resident.

Full details are in [`rq1-income/README.md`](rq1-income/README.md).

### 1. Quick start

```r
# 1. Install the packages (once)
install.packages(c("tidyverse", "sf", "tigris", "tidycensus", "knitr",
                   "patchwork", "sandwich", "lmtest", "scales"))

# 2. From the repository root, run everything
source("rq1-income/run_all.R")
# (or setwd("rq1-income") first and run source("run_all.R"))
```

- **What `run_all.R` does:** it runs `R/01_load_data.R` to `R/07_save_outputs.R` in order.
- **Census API key:** needed, because `01_load_data.R` pulls ACS income and population with `tidycensus`. Set it up as in RQ2 section 3 below.
- **Outputs:** the delivered tables and figures are in `rq1-income/output/`. Set `write_rerun_outputs <- TRUE` in `run_all.R` to also save a fresh run to `output/rerun/`.

### 2. Data sources

| Data | Snapshot | Where it comes from | How the repo gets it |
|---|---|---|---|
| CaBi station locations (877 stations system-wide) | 2026-11-21 | DC Open Data, Capital Bikeshare Locations (DCGIS), https://opendata.dc.gov/datasets/DCGIS::capital-bikeshare-locations | committed: `rq1-income/data/stations_dc_clean_2026-11-21.csv` |
| OpenStreetMap bike lanes (3,761 segments: separated / painted / shared) | 2026-01-01 | Geofabrik DC extract, same rules as RQ2 | committed: `rq1-income/data/osm_bike_lanes_2026-01-01.geojson` |
| ACS 5-year, tract level: median household income (B19013_001), population (B01003_001) | 2020–2024 | U.S. Census Bureau API | downloaded with `tidycensus` |
| Census tracts, 2020 boundaries | 2020 | Census TIGER/Line | downloaded with `tigris::tracts("DC", year = 2020)` |

### 3. Folder layout

```
rq1-income/
├── README.md
├── run_all.R                    runs the scripts in order
├── index.qmd                    source of the RQ1 web page
├── R/
│   ├── 01_load_data.R           stations, tracts, ACS, bike lanes
│   ├── 02_stations_by_tract.R   stations per tract, per 10,000 residents and per sq mi
│   ├── 03_lanes_by_tract.R      lanes clipped to tracts, lane miles per sq mi
│   ├── 04_income_quintiles.R    comparison by income quintile
│   ├── 05_models.R              three OLS models, plain and HC3
│   ├── 06_figures.R             map and bar charts
│   └── 07_save_outputs.R        optional rerun outputs
├── data/                        station snapshot, bike lanes, ACS reference copy
├── output/                      tract table, quintile summary, regressions, figures
└── slides/rq1_slides.pptx
```

### 4. Key results

**Supply by income quintile** (197 tracts with a published median income):

| Income quintile | Tracts | Stations / 10k residents | % tracts with no station | Lane mi / sq mi | % tracts with no lanes |
|---|---|---|---|---|---|
| Q1 (lowest) | 40 | **4.18** | **27.5** | **2.44** | **22.5** |
| Q2 | 39 | 7.37 | 17.95 | 5.20 | 2.56 |
| Q3 | 39 | 8.97 | 10.26 | 7.72 | 5.13 |
| Q4 | 39 | 6.30 | 15.38 | 9.21 | 5.13 |
| Q5 (highest) | 40 | 7.00 | 10.00 | 6.72 | 5.00 |

**Holding population density constant** (OLS, n = 197, HC3 p-values):

| Outcome | Income ($10k) | log(pop. density + 1) | R² |
|---|---|---|---|
| Stations per 10k residents | 0.095 (p = 0.345) | −1.842 (p = 0.089) | 0.027 |
| Lane miles per sq mi, all lanes | **0.267 (p < 0.001)** | **3.802 (p < 0.001)** | 0.335 |
| Lane miles per sq mi, separated lanes | 0.028 (p = 0.364) | **0.991 (p = 0.002)** | 0.060 |

### 5. Method notes and limitations

- **Unit.** One row is one 2020 census tract in DC (206 tracts). Nine tracts have no published median income, so income analyses use 197.
- **Stations are counted by location, not by the operator's region label.** 424 active stations fall inside DC tracts; the "Washington, DC" label covers only 402.
- **Active stations only.** Two DC stations were temporarily out of service on the snapshot day. Counting them (426) changes a few Q3/Q4 cells slightly and no conclusion.
- **Quintiles** are cut at the income quintile points (group sizes 40/39/39/39/40).
- **Lane fragments under 1 m** left by clipping along tract boundaries are dropped.
- **Snapshots.** Stations are from Nov 2026 and lanes from Jan 2026. RQ1 describes the network as it stands. It cannot show change over time.
- **Correlation, not causation.** The results describe where supply is, not why.

---

## RQ2: New Capital Bikeshare stations in high-density DC tracts in 2027

The `rq2-cabi/` folder holds the code and data for the RQ2 part of our final project. Starting from public raw data, it produces every number and chart on the RQ2 slides. All RQ2 results can be reproduced by running `rq2-cabi/run_all.R`.

**Research question.** How many Capital Bikeshare (CaBi) stations will be allocated in 2027 within census tracts that are currently identified as having high station density?

**Answer.** We expect about **5 new stations (4.5) in high-density tracts in 2027, likely 1 to 8**, out of about **18 across all of DC, likely 14 to 30**. The forecast comes from a Lasso regression. The likely range comes from time-based cross-validation.

---

### 1. Quick start

All RQ2 code and data are in the `rq2-cabi/` folder of the repository. Run everything from inside that folder.

```r
# 1. Install the packages (once)
install.packages(c("tidyverse", "sf", "tigris", "tidycensus", "tidymodels",
                   "glmnet", "ranger", "patchwork"))

# 2. Set the working directory to the rq2-cabi folder, for example:
setwd("path/to/your/repo/rq2-cabi")

# 3. Run everything
source("run_all.R")
```

From a terminal, go into the folder first: `cd rq2-cabi`, then `Rscript run_all.R`.

- **What `run_all.R` does:** it runs scripts 01 to 08 in order. Scripts 02 and 06 only rebuild files that are already in `data/input/`, so they are skipped unless you set `REBUILD_INPUTS <- TRUE` at the top of `run_all.R` (see section 3).
- **First run:** downloads about 500 MB of CaBi trip files into `data/raw/` and takes about 10–15 minutes. Later runs skip any file that is already on disk.
- **Census API key:** not needed to run the code. Both ACS files are already in `data/input/acs/`. You only need a key if you delete those files and want to download them again; see section 3.
- Every script uses paths relative to the `rq2-cabi` folder, so you can also run any single script once the scripts before it have run, for example `source("R/08_model_forecast.R")`.

Tested with R 4.6.1 on macOS. `session_info.txt` lists the exact package versions from the last full run (it is written by `run_all.R`).

---

### 2. Data sources

| Data | Years | Where it comes from | How the repo gets it |
|---|---|---|---|
| CaBi trip history (one row per trip) | Jan 2019 – Dec 2023 | https://s3.amazonaws.com/capitalbikeshare-data/ (monthly zips; overview at https://capitalbikeshare.com/system-data) | downloaded by `R/01_download_raw_data.R` into `data/raw/cabi_trips/` (git-ignored) |
| CaBi trip starts per station and month | Jan 2024 – Oct 2026 | CaBi monthly trip files: 2024-01 to 2024-11 from the S3 bucket above; 2024-12 to 2026-10 are not on the bucket, so we use the monthly csv files our team downloaded (team Google Drive: https://drive.google.com/drive/folders/148TmXmXqDyAxImVSuHmsIiSI2gTHQLGL) | committed: `data/input/cabi/trip_starts_by_location_month.csv`; rebuilt exactly by `R/02_aggregate_trips_2024_2026.R` |
| CaBi station list (id, name) | 2026 | our team's list built from CaBi data | committed: `data/input/cabi/cabi_stations_all.csv` (used only to fill in station names) |
| Census tracts, 2020 boundaries | 2020 | Census TIGER/Line, https://www2.census.gov/geo/tiger/TIGER2020/TRACT/ | downloaded with `tigris::tracts("DC", year = 2020)` into `data/raw/tracts/` |
| American Community Survey 5-year, tract level | 2019–2023 and 2020–2024 | U.S. Census Bureau API, https://api.census.gov | committed: `data/input/acs/*.csv`. They can be re-created with `tidycensus` (section 3). |
| LODES Workplace Area Characteristics (jobs by block) | 2022 and 2023 | https://lehd.ces.census.gov/data/lodes/LODES8/dc/wac/ | downloaded into `data/raw/lodes/` |
| OpenStreetMap bike lanes (Jan 1 snapshots) | 2024, 2025, 2026 | OpenStreetMap dated DC extracts from Geofabrik, https://download.geofabrik.de/north-america/us/district-of-columbia/district-of-columbia-YYMMDD.osm.pbf (240101, 250101, 260101) | committed: `data/input/osm_bike_lanes/*.geojson`; rebuilt by `R/06_osm_bike_lanes.R` |

**ACS variables used:**

| Variable | Code |
|---|---|
| Median household income | B19013_001 |
| Population | B01003_001 |
| Median age | B01002_001 |
| Households | B11001_001 |
| Households with no vehicle, owner / renter | B25044_003, B25044_010 |
| Workers | B08301_001 |
| Commuters by transit / bicycle | B08301_010, B08301_018 |
| White / Black residents | B02001_002, B02001_003 |

---

### 3. Optional: rebuilding the committed inputs

The repository commits four small derived inputs so that it runs without a key or extra downloads. Each can be rebuilt from public raw data.

**ACS (Census API key needed).**

1. Request a free key at https://api.census.gov/data/key_signup.html. It arrives by email.
2. Store it so R can see it. Run this once in R; it saves the key to your `~/.Renviron`:
   ```r
   tidycensus::census_api_key("YOUR_KEY_HERE", install = TRUE)
   ```
   Then restart R. Or add the line `CENSUS_API_KEY=YOUR_KEY_HERE` to `~/.Renviron` yourself.
3. Delete the csv file(s) in `data/input/acs/` that you want to rebuild, and run `R/01_download_raw_data.R`. The script reads the key with `Sys.getenv("CENSUS_API_KEY")`. We checked that it reproduces the committed files exactly.

**2024–2026 trip aggregate (`R/02_aggregate_trips_2024_2026.R`).**
1. The script downloads 2024-01 to 2024-11 from the CaBi S3 bucket into `data/raw/cabi_trips_2024_2026/`.
2. Put the monthly files `202412-capitalbikeshare-tripdata.csv` … `202610-capitalbikeshare-tripdata.csv` in the same folder. They come from our team Google Drive (section 2), about 2.4 GB.
3. Set `REBUILD_INPUTS <- TRUE` in `run_all.R`, or run the script on its own. It overwrites `data/input/cabi/trip_starts_by_location_month.csv`.

We checked that the rebuilt file is byte-for-byte identical to the committed one (47,057 rows, 18,282,869 trip starts). A trip is counted in the month it started.

**Bike lanes (`R/06_osm_bike_lanes.R`).** The script downloads three Geofabrik extracts (about 20 MB each) into `data/raw/osm/` and overwrites the geojson files in `data/input/osm_bike_lanes/`.
- 2024: the R script reproduces the committed file byte for byte.
- 2025 and 2026: the committed files were made by our team's Python port of the same rules. The R script keeps 16–18 more short pieces and differs by less than 0.5 mile in any group.
- Effect on the results: we re-ran the models with the R-made files. Every number on the slides stays the same (Lasso Q4 4.54, range 1.1–8.0; DC 18.0, range 13.7–29.5).

---

### 4. Repository layout and scripts

```
rq2-cabi/
├── (README: see the RQ2 section of the root README.md)
├── run_all.R                    runs the scripts in order
├── R/
│   ├── 01_download_raw_data.R          Part 1 (slide 3)
│   ├── 02_aggregate_trips_2024_2026.R  Part 1, optional rebuild
│   ├── 03_station_history.R            Part 1
│   ├── 04_build_tract_panel.R          Part 1
│   ├── 05_descriptive_plots.R          Part 1
│   ├── 06_osm_bike_lanes.R             Part 2 (slide 4), optional rebuild
│   ├── 07_add_features.R               Part 2
│   └── 08_model_forecast.R             Part 2
├── data/
│   ├── input/        small inputs, committed (ACS, OSM lanes, CaBi 2024-2026 aggregate, station list)
│   ├── raw/          large downloads, git-ignored (CaBi trip files, tracts, LODES, OSM extracts)
│   └── processed/    intermediate tables made by scripts 03, 04 and 07
├── output/
│   ├── tables/       results (csv)
│   └── figures/      charts (png)
└── session_info.txt  R and package versions of the last run
```

Each script starts with a short header (two or three lines) that says what it does and what it saves. Scripts 06 to 08 use the tidyverse, sf and tidymodels code we learned in class.

| Script | What it does | Reads | Writes |
|---|---|---|---|
| `01_download_raw_data.R` | Downloads CaBi trips 2019–2023, DC tracts and LODES. Downloads ACS only if the committed csv files are missing. | internet | `data/raw/...` |
| `02_aggregate_trips_2024_2026.R` (optional) | Rebuilds the committed 2024–2026 trip aggregate from the monthly trip files (section 3). | 2024-01 to 2026-10 monthly trip files in `data/raw/cabi_trips_2024_2026/`, station list | `data/input/cabi/trip_starts_by_location_month.csv` |
| `03_station_history.R` | Counts trip starts per station and month (Jan 2019 – Oct 2026). Finds each station's first and last month, its coordinates and name. Flags stations that were already open in Jan 2019 (left-censored) and test or warehouse ids (suspect). | trip zips, `data/input/cabi/` | `data/processed/rq2_station_month_starts_2019_2026.csv`, `rq2_station_history.csv` |
| `04_build_tract_panel.R` | Places stations in DC tracts and flags likely relocations. Counts stations open on Jan 1, new stations and closures for each tract and year. Assigns the year-start density group. | station history, tracts, ACS 2020–2024 | `data/processed/rq2_station_tract.csv`, `rq2_tract_year_panel.csv`, `rq2_tract_baseline_2026.csv`, `rq2_group_year_summary.csv` |
| `05_descriptive_plots.R` | Counts new stations by year and density group. | tract-year panel | `output/tables/rq2_new_by_year_group.csv`, `output/figures/rq2_new_by_start_group.png` |
| `06_osm_bike_lanes.R` (optional) | Rebuilds the committed bike-lane maps from Geofabrik extracts (section 3). | Geofabrik `.osm.pbf` files | `data/input/osm_bike_lanes/*.geojson`, `*_summary.csv` |
| `07_add_features.R` | Adds Jan-1 features (distance to the nearest station, last year's new stations, bike lanes, ACS, jobs) and empty 2027 rows. | scripts 03–04 outputs, tracts, OSM lanes, ACS, LODES | `data/processed/rq2_model_panel.csv` (1,854 rows) |
| `08_model_forecast.R` | Linear regression, Lasso and random forest (tidymodels): train 2020–2024, test 2025–2026, choose the lowest RMSE, refit 2020–2026, forecast 2027, range from time-based CV. | model panel | `output/tables/rq2_*.csv`, `output/figures/rq2_models.png`, `rq2_cv.png` |

---

### 5. Who did what

| Part | Owner | Slide | Scripts | README sections it backs |
|---|---|---|---|---|
| 1. What happened, 2020–2026 | Wenjie | slide 3 | `01`, `02`, `03`, `04`, `05` | data sources for trips, tracts and ACS; descriptive table in "Key results"; unit, outcome, density groups and relocations in "Method notes" |
| 2. Model and 2027 forecast | Rui | slide 4 | `06`, `07`, `08` | data sources for lanes and LODES; model test and forecast in "Key results"; features, model choice, CV range and randomness in "Method notes" |

Part 2 reads what Part 1 writes to `data/processed/` (`rq2_tract_year_panel.csv`, `rq2_tract_baseline_2026.csv`, `rq2_station_history.csv`). Part 1 must run first; `run_all.R` runs both parts in order.

### 6. Outputs and the slides

| Slide | Content | File |
|---|---|---|
| Slide 3 ("What happened, 2020–2026") | New stations per year by Jan-1 density group; Q4 got 25 of 118 | `output/figures/rq2_new_by_start_group.png`, `output/tables/rq2_new_by_year_group.csv` |
| Slide 4: big numbers | Q4 ≈ 5 (1 to 8), DC ≈ 18 (14 to 30) | `output/tables/rq2_forecast_2027.csv` (rows with `selected = TRUE`) |
| Slide 4: Q4 bar chart | Q4 new stations 2020–2026 + 2027 forecast | `rq2_new_by_year_group.csv` (Q4 column) + `rq2_forecast_2027.csv` |
| Slide 4: model table | RMSE / MAE / Q4 guess for the three models | `output/tables/rq2_test_metrics.csv` |
| Slide 4: drivers | Lasso keeps protected lanes (+), stations at year start (+), population density (−) | `output/tables/rq2_lasso_coefs.csv`, `rq2_rf_importance.csv`, `output/figures/rq2_models.png` |
| Method backup | Cross-validation by year | `output/tables/rq2_cv_folds.csv`, `rq2_cv_tract_metrics.csv`, `output/figures/rq2_cv.png` |

**What each output file holds:**

| File | What it shows |
|---|---|
| `output/tables/rq2_new_by_year_group.csv` | New stations per year in each Jan-1 density group, 2020–2026. |
| `output/figures/rq2_new_by_start_group.png` | Chart of the same counts (slide 3). |
| `output/tables/rq2_test_metrics.csv` | RMSE and MAE of the three models on the 2025–2026 test years. Lasso has the lowest RMSE, so it is the final model. |
| `output/tables/rq2_forecast_2027.csv` | 2027 forecast for Q4 tracts and all of DC for each model, with the likely range from time-based cross-validation. |
| `output/tables/rq2_forecast_2027_tracts.csv` | Lasso forecast of new stations in 2027 for each census tract. |
| `output/tables/rq2_lasso_coefs.csv` | Coefficients of the final Lasso model. A coefficient of 0 means Lasso dropped that variable. |
| `output/tables/rq2_rf_importance.csv` | Variable importance from the random forest, to compare with the variables Lasso kept. |
| `output/tables/rq2_cv_folds.csv` | For each year 2022–2026: predicted vs. actual new stations for Q4 and all of DC, from a model trained on earlier years only. |
| `output/tables/rq2_cv_tract_metrics.csv` | Tract-level RMSE and MAE of each model, pooled over all five cross-validation years (2022–2026). |
| `output/figures/rq2_models.png` | Model comparison chart (slide 4). |
| `output/figures/rq2_cv.png` | Predicted vs. actual new stations in each cross-validation year. |

---

### 7. Key results

**What happened, 2020–2026** (202 tracts, groups set on Jan 1 of each year, relocations removed):

| Year | No station | Q1 | Q2 | Q3 | Q4 | Total |
|---|---|---|---|---|---|---|
| 2020 | 2 | 3 | 3 | 4 | 5 | 17 |
| 2021 | 2 | 1 | 3 | 2 | 3 | 11 |
| 2022 | 6 | 4 | 4 | 3 | 2 | 19 |
| 2023 | 5 | 9 | 5 | 1 | 7 | 27 |
| 2024 | 8 | 3 | 2 | 3 | 1 | 17 |
| 2025 | 1 | 2 | 2 | 4 | 6 | 15 |
| 2026 (Jan–Oct) | 0 | 1 | 1 | 9 | 1 | 12 |
| **Total** | 24 | 23 | 20 | 26 | **25** | **118** |

High-density (Q4) tracts got 25 of 118 new stations, about 1 in 5. That is roughly their share of tract-years. In 92.6% of tract-years no station was added.

**Model test, 2025–2026** (trained on 2020–2024; actual totals were Q4 = 7 and DC = 27):

| Model | RMSE | MAE | Q4 predicted | DC predicted |
|---|---|---|---|---|
| **Lasso (chosen: lowest RMSE)** | **0.325** | 0.144 | 8.3 | 35.2 |
| Linear regression | 0.327 | 0.143 | 8.3 | 35.1 |
| Random forest | 0.336 | 0.141 | 8.0 | 34.7 |

**2027 forecast (Lasso refit on 2020–2026):**

| Area | Tracts | Forecast | Likely range |
|---|---|---|---|
| High-density (Q4) tracts | 42 | 4.5 | 1.1 – 8.0 |
| All DC | 202 | 18.0 | 13.7 – 29.5 |

**Lasso keeps three variables:**
- protected bike lanes per km² (+)
- stations at the start of the year (+)
- residents per km² (−)

Random forest importance agrees that protected lanes and distance to the nearest station matter.

---

### 8. Method notes

- **Unit and outcome.** One row is one census tract in one year. The outcome `new_alloc` is the number of stations that first appear in the trip data that year, minus likely relocations. A relocation is a new id within 150 m and 6 months of a station that closed.
- **High density.** Stations per km² of land. Q1–Q4 are quartiles among tracts that have at least one station; tracts with no station form group "0". Four tracts are excluded: the National Mall and three tracts with fewer than 100 households.
- **Groups are set on January 1 of each year.** If groups were set from the October 2026 map, a tract that gained stations in 2023 would count as "high density" because of those very stations. That circular grouping gives Q4 40 new stations instead of 25. Year-start groups also match the forecast, where we only know density on Jan 1, 2027.
- **Features** are all measured on Jan 1, so the 2027 rows can be filled in. For the 2027 rows, stations open in October 2026 stand in for Jan 1, 2027.
- **Model choice.** We compared three models from class: linear regression, Lasso and random forest. We trained them on 2020–2024, tested them on 2025–2026, and chose the lowest test RMSE. Within each training set, the Lasso penalty is tuned by 5-fold cross-validation.
- **Likely range from time-based cross-validation.** For each year Y from 2022 to 2026, the model is trained only on the years before Y and predicts Y. The range is the 2027 forecast plus the smallest and the largest error of those five yearly totals. We cut the folds by year rather than at random so that a model never learns from the future.
- **2026 is a partial year** (January–October). As a training year its outcome is scaled to 12 months. As a test year, predictions are scaled to 10 months.
- **Randomness.** `08_model_forecast.R` calls `set.seed(2027)` once at the top. The random steps (CV splits and the random forest) always run in the same order, so the results are identical on every run. The recipe (`step_normalize()`) is made again before each model is fit, because making a recipe also uses the random number generator.

---

### 9. Limitations

- **Small numbers.** Each group gets about 0–9 new stations a year, so rankings flip easily, and five CV years is a short record.
- **Mostly zeros.** No single tract is easy to predict, and all three models over-predicted the DC total in 2025–2026 (about 35 vs 27).
- **Opening dates.** The opening date is the first trip in the data. Stations that existed before 2019 cannot be dated, so 2019 is used only for the lag feature.
- **Relocation rule.** The 150 m / 6 month rule is a heuristic.
- **Bike lanes.** Before 2024 the lanes come from the 2024 snapshot, because no earlier snapshot was available.
- **Trip files after November 2024** are not on the public CaBi S3 bucket, so rebuilding the 2024–2026 aggregate needs our team's copies of those monthly files.
- **ACS.** ACS figures are 5-year averages. Missing incomes and ages are filled with the median.
- **Correlation, not causation.** The "drivers" describe where stations went, not why.
