library(tidyverse)
library(sf)
library(tigris)
library(tidycensus)

if (!exists("rq1_dir")) {
  rq1_dir <- if (dir.exists("rq1-income")) "rq1-income" else "."
}

stations <- read_csv(file.path(rq1_dir, "data", "stations_dc_clean_2026-11-21.csv"),
                     col_types = cols(station_id = col_character())) |>
  filter(active_at_snapshot == TRUE)

tracts <- tracts(state = "DC", year = 2020, cb = FALSE) |>
  select(GEOID, ALAND, geometry)

acs <- get_acs(
  geography = "tract",
  state = "DC",
  variables = c(median_income = "B19013_001",
                population    = "B01003_001"),
  year = 2024,
  survey = "acs5",
  geometry = FALSE
) |>
  select(GEOID, variable, estimate) |>
  pivot_wider(names_from = variable, values_from = estimate) |>
  mutate(median_income = if_else(median_income < 0, NA_real_, median_income))

lanes <- st_read(file.path(rq1_dir, "data", "osm_bike_lanes_2026-01-01.geojson"),
                 quiet = TRUE) |>
  select(group)

tracts_p <- tracts |> st_transform(26918)
stations_sf <- stations |>
  st_as_sf(coords = c("longitude", "latitude"), crs = 4326) |>
  st_transform(26918)
lanes <- lanes |> st_transform(26918)
