# This script runs the whole RQ2 analysis, scripts 01 to 08 in order, from the repository folder.
# Scripts 02 and 06 only rebuild files that are already in data/input/, so they are skipped unless REBUILD_INPUTS is TRUE.
# AI disclosure: see README.

REBUILD_INPUTS <- FALSE

# Part 1 (slide 3): what happened 2020-2026
source("R/01_download_raw_data.R")
if (REBUILD_INPUTS) source("R/02_aggregate_trips_2024_2026.R")
source("R/03_station_history.R")
source("R/04_build_tract_panel.R")
source("R/05_descriptive_plots.R")

# Part 2 (slide 4): model and 2027 forecast
if (REBUILD_INPUTS) source("R/06_osm_bike_lanes.R")
source("R/07_add_features.R")
source("R/08_model_forecast.R")

# save the R and package versions
writeLines(capture.output(sessionInfo()), "session_info.txt")
