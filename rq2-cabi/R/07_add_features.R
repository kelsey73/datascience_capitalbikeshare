# This script adds Jan 1 features (stations, bike lanes, ACS, jobs) to each tract-year and adds 2027 rows to forecast.
# It saves the result as data/processed/rq2_model_panel.csv.
# AI disclosure: see README.

library(sf)
library(tidyverse)

crs_m <- 26985   # DC state plane, meters

# Tracts and one point inside each tract
tr <- st_read("data/raw/tracts/dc_tracts_2020.gpkg", quiet = TRUE) |>
  select(GEOID) |>
  mutate(GEOID = as.character(GEOID)) |>
  st_transform(crs = crs_m)
tr_pt <- suppressWarnings(st_point_on_surface(tr))

# Panel 2019-2026 plus 2027 rows (stations open in Oct 2026 stand in for Jan 2027)
pan <- read_csv("data/processed/rq2_tract_year_panel.csv",
                col_types = cols(GEOID = "c", group_start = "c",
                                 baseline_group_area = "c", baseline_group_pop = "c"))
base <- read_csv("data/processed/rq2_tract_baseline_2026.csv",
                 col_types = cols(GEOID = "c", group_area = "c", group_pop = "c"))

p27 <- pan |>
  filter(year == 2026) |>
  select(GEOID, excluded, land_km2, popE, hhE, baseline_group_area, baseline_group_pop) |>
  left_join(select(base, GEOID, stations_2026_10, group_area), by = "GEOID") |>
  mutate(year = 2027, partial_year = NA, stock_start = stations_2026_10,
         new = NA_real_, new_alloc = NA_real_, closed = NA_real_,
         density_start = stock_start / land_km2,
         density_pop_start = stock_start / (popE / 1000),
         group_start = group_area) |>
  select(names(pan))

pan <- bind_rows(pan, p27) |>
  arrange(GEOID, year) |>
  mutate(forecast_row = year == 2027) |>
  select(-popE, -hhE)   # added back from ACS below

# Last year's new stations
last_year <- pan |>
  mutate(year = year + 1) |>
  select(GEOID, year, new_lag1 = new, new_alloc_lag1 = new_alloc)
pan <- left_join(pan, last_year, by = c("GEOID", "year"))

# Distance to the nearest open station on Jan 1
sh <- read_csv("data/processed/rq2_station_history.csv", col_types = cols(station_id = "c")) |>
  filter(!suspect, !is.na(lat), lat != 0) |>
  st_as_sf(coords = c("lng", "lat"), crs = 4326) |>
  st_transform(crs = crs_m)

dist_y <- tibble()
for (y in 2019:2027) {
  m <- if_else(y == 2027, "2026-10", str_c(y, "-01"))
  open <- filter(sh, first_month <= m, last_month >= m)
  d <- st_distance(tr_pt, open)
  units(d) <- NULL
  dist_y <- bind_rows(dist_y, tibble(GEOID = tr_pt$GEOID, year = y,
                                     dist_nearest_km = apply(d, 1, min) / 1000))
}
pan <- left_join(pan, dist_y, by = c("GEOID", "year"))

# Bike lane miles per tract, for each Jan-1 snapshot (2024-2026)
lanes <- tibble()
for (v in 2024:2026) {
  l <- st_read(str_c("data/input/osm_bike_lanes/osm_bike_lanes_", v, "-01-01.geojson"), quiet = TRUE) |>
    select(group) |>
    st_transform(crs = crs_m)
  x <- suppressWarnings(st_intersection(l, tr))   # split lanes at tract borders
  x$mi <- as.numeric(st_length(x)) / 1609.344
  lanes <- bind_rows(lanes, st_drop_geometry(x) |>
    group_by(GEOID) |>
    summarize(lane_mi_separated = sum(if_else(group == "separated", mi, 0)),
              lane_mi_painted = sum(if_else(group == "painted", mi, 0)),
              lane_mi_shared = sum(if_else(group == "shared", mi, 0))) |>
    mutate(lane_version = v))
}
# 0 miles for tracts with no lanes
lanes <- expand_grid(lane_version = 2024:2026, GEOID = tr$GEOID) |>
  left_join(lanes, by = c("GEOID", "lane_version")) |>
  replace_na(list(lane_mi_separated = 0, lane_mi_painted = 0, lane_mi_shared = 0)) |>
  mutate(lane_mi_total = lane_mi_separated + lane_mi_painted + lane_mi_shared)

# years before 2024 use the 2024 map, 2027 uses the 2026 map
pan <- pan |>
  mutate(lane_version = case_when(year < 2024 ~ 2024L,
                                  year > 2026 ~ 2026L,
                                  TRUE ~ as.integer(year)),
         lane_imputed = year < 2024 | year > 2026) |>
  left_join(lanes, by = c("GEOID", "lane_version")) |>
  mutate(lane_mi_separated_km2 = lane_mi_separated / land_km2,
         lane_mi_painted_km2 = lane_mi_painted / land_km2,
         lane_mi_shared_km2 = lane_mi_shared / land_km2,
         lane_mi_total_km2 = lane_mi_total / land_km2)

# ACS: 2019-2023 for years up to 2023, 2020-2024 after
acs_2023 <- read_csv("data/input/acs/acs_2019_2023_dc_tracts.csv", col_types = cols(GEOID = "c")) |>
  mutate(acs_vintage = "2019-2023")
acs_2024 <- read_csv("data/input/acs/acs_2020_2024_dc_tracts.csv", col_types = cols(GEOID = "c")) |>
  mutate(acs_vintage = "2020-2024")

acs <- bind_rows(acs_2023, acs_2024) |>
  mutate(med_incomeE = incomeE,
         med_ageE = ageE,
         share_no_car = if_else(hhE > 0, (no_car_ownE + no_car_rentE) / hhE, NA_real_),
         share_transit = if_else(workersE > 0, transitE / workersE, NA_real_),
         share_bike = if_else(workersE > 0, bikeE / workersE, NA_real_),
         share_white = if_else(popE > 0, whiteE / popE, NA_real_),
         share_black = if_else(popE > 0, blackE / popE, NA_real_)) |>
  select(GEOID, acs_vintage, popE, hhE, med_incomeE, med_ageE,
         share_no_car, share_transit, share_bike, share_white, share_black)

pan <- pan |>
  mutate(acs_vintage = if_else(year <= 2023, "2019-2023", "2020-2024")) |>
  left_join(acs, by = c("GEOID", "acs_vintage")) |>
  mutate(pop_km2 = popE / land_km2)

# LODES jobs: add up census blocks to tracts (2022 for years up to 2022, 2023 after)
jobs_2022 <- read_csv("data/raw/lodes/dc_wac_S000_JT00_2022.csv.gz",
                      col_types = cols(w_geocode = "c", .default = "d")) |>
  mutate(lodes_year = 2022L)
jobs_2023 <- read_csv("data/raw/lodes/dc_wac_S000_JT00_2023.csv.gz",
                      col_types = cols(w_geocode = "c", .default = "d")) |>
  mutate(lodes_year = 2023L)

jobs <- bind_rows(jobs_2022, jobs_2023) |>
  mutate(GEOID = str_sub(w_geocode, 1, 11)) |>
  group_by(lodes_year, GEOID) |>
  summarize(jobs = sum(C000)) |>
  ungroup()

pan <- pan |>
  mutate(lodes_year = if_else(year <= 2022, 2022L, 2023L)) |>
  left_join(jobs, by = c("GEOID", "lodes_year")) |>
  replace_na(list(jobs = 0)) |>
  mutate(jobs_km2 = jobs / land_km2)

# Save
pan <- pan |>
  arrange(GEOID, year) |>
  select(GEOID, year, forecast_row, partial_year, excluded, new, new_alloc, closed, everything())
write_csv(pan, "data/processed/rq2_model_panel.csv")
