library(tidyverse)
library(sf)
library(tigris)
library(tidycensus)

stations <- read_csv(here::here("data", "stations_dc_clean_2026-11-21.csv"),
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

tracts_p <- tracts |> st_transform(26918)
stations_sf <- stations |>
  st_as_sf(coords = c("longitude", "latitude"), crs = 4326) |>
  st_transform(26918)

stations_by_tract <- stations_sf |>
  st_join(tracts_p, join = st_within) |>
  st_drop_geometry() |>
  filter(!is.na(GEOID)) |>
  group_by(GEOID) |>
  summarise(station_count = n(),
            capacity_total = sum(capacity),
            .groups = "drop")

rq1_tracts <- tracts_p |>
  st_drop_geometry() |>
  left_join(acs, by = "GEOID") |>
  left_join(stations_by_tract, by = "GEOID") |>
  mutate(
    station_count = replace_na(station_count, 0),
    capacity_total = replace_na(capacity_total, 0),
    land_sqmi = ALAND / 2589988.11,
    stations_per_10k = if_else(population > 0,
                               station_count / population * 10000,
                               NA_real_),
    stations_per_sqmi = station_count / land_sqmi,
    capacity_per_10k = if_else(population > 0,
                               capacity_total / population * 10000,
                               NA_real_),
    pop_density_sqmi = population / land_sqmi,
    has_station = as.integer(station_count > 0)
  )

income_breaks <- quantile(rq1_tracts$median_income,
                          probs = seq(0, 1, 0.2), na.rm = TRUE)

rq1_quintiles <- rq1_tracts |>
  filter(!is.na(median_income)) |>
  mutate(income_quintile = cut(median_income, breaks = income_breaks,
                               include.lowest = TRUE, labels = FALSE)) |>
  group_by(income_quintile) |>
  summarise(
    n_tracts = n(),
    mean_stations = mean(station_count),
    mean_stations_per_10k = mean(stations_per_10k),
    mean_stations_per_sqmi = mean(stations_per_sqmi),
    mean_capacity_per_10k = mean(capacity_per_10k),
    pct_tracts_no_station = (1 - mean(has_station)) * 100,
    .groups = "drop"
  )

rq1_quintiles |>
  knitr::kable(digits = 2)

p_stations <- rq1_quintiles |>
  mutate(quintile_label = factor(income_quintile,
                                 levels = 1:5,
                                 labels = c("Q1 lowest", "Q2", "Q3", "Q4",
                                            "Q5 highest"))) |>
  ggplot(aes(x = quintile_label, y = mean_stations_per_10k)) +
  geom_col(fill = "#4C72B0", width = 0.62) +
  labs(
    title = "Lower-income tracts have fewer Capital Bikeshare stations per resident",
    x = "Tract median household income quintile",
    y = "Mean stations per 10,000 residents"
  ) +
  theme_minimal()

p_stations

tracts_p |>
  left_join(rq1_tracts |>
              select(GEOID, stations_per_10k),
            by = "GEOID") |>
  ggplot(aes(fill = stations_per_10k)) +
  geom_sf(color = "white", linewidth = 0.1) +
  scale_fill_viridis_c(option = "mako", na.value = "grey85",
                       limits = c(0, 30), oob = scales::squish) +
  labs(
    title = "Capital Bikeshare stations per 10,000 residents, by census tract",
    fill = "Stations per 10,000 residents"
  ) +
  theme_void()

rq1_model <- rq1_tracts |>
  filter(!is.na(median_income), !is.na(stations_per_10k)) |>
  mutate(income_10k = median_income / 10000,
         log_pop_density = log1p(pop_density_sqmi)) |>
  lm(stations_per_10k ~ income_10k + log_pop_density, data = _)

summary(rq1_model)

lanes <- st_read(here::here("data", "osm_bike_lanes_2026-01-01.geojson")) |>
  select(group) |>
  st_transform(26918)

min_lane_seg_m <- 1

lanes_by_tract <- lanes |>
  st_intersection(tracts_p |> select(GEOID)) |>
  mutate(seg_m = as.numeric(st_length(geometry))) |>
  filter(seg_m >= min_lane_seg_m) |>
  mutate(seg_mi = seg_m / 1609.344) |>
  st_drop_geometry() |>
  group_by(GEOID, group) |>
  summarise(lane_mi = sum(seg_mi), .groups = "drop") |>
  pivot_wider(names_from = group,
              values_from = lane_mi,
              values_fill = 0,
              names_prefix = "lanes_") |>
  rename(lanes_separated_mi = lanes_separated,
         lanes_painted_mi = lanes_painted,
         lanes_shared_mi = lanes_shared) |>
  mutate(lanes_total_mi = lanes_separated_mi + lanes_painted_mi +
           lanes_shared_mi)

rq1_full <- rq1_tracts |>
  left_join(lanes_by_tract, by = "GEOID") |>
  mutate(
    across(starts_with("lanes_") & ends_with("_mi"),
           ~ replace_na(.x, 0)),
    lanes_total_per_sqmi = lanes_total_mi / land_sqmi,
    lanes_separated_per_sqmi = lanes_separated_mi / land_sqmi,
    lanes_painted_per_sqmi = lanes_painted_mi / land_sqmi,
    lanes_shared_per_sqmi = lanes_shared_mi / land_sqmi
  )

rq1_quintiles_lanes <- rq1_full |>
  filter(!is.na(median_income)) |>
  mutate(income_quintile = cut(median_income, breaks = income_breaks,
                               include.lowest = TRUE, labels = FALSE)) |>
  group_by(income_quintile) |>
  summarise(
    n_tracts = n(),
    mean_lanes_total_per_sqmi = mean(lanes_total_per_sqmi),
    mean_lanes_separated_per_sqmi = mean(lanes_separated_per_sqmi),
    mean_lanes_painted_per_sqmi = mean(lanes_painted_per_sqmi),
    mean_lanes_shared_per_sqmi = mean(lanes_shared_per_sqmi),
    pct_tracts_no_lanes = mean(lanes_total_mi == 0) * 100,
    .groups = "drop"
  )

rq1_quintiles_lanes |>
  knitr::kable(digits = 2)

rq1_model_lanes <- rq1_full |>
  filter(!is.na(median_income)) |>
  mutate(income_10k = median_income / 10000,
         log_pop_density = log1p(pop_density_sqmi)) |>
  lm(lanes_total_per_sqmi ~ income_10k + log_pop_density, data = _)

summary(rq1_model_lanes)

rq1_model_lanes_separated <- rq1_full |>
  filter(!is.na(median_income)) |>
  mutate(income_10k = median_income / 10000,
         log_pop_density = log1p(pop_density_sqmi)) |>
  lm(lanes_separated_per_sqmi ~ income_10k + log_pop_density, data = _)

summary(rq1_model_lanes_separated)

if (requireNamespace("sandwich", quietly = TRUE) &&
    requireNamespace("lmtest", quietly = TRUE)) {
  for (m in list(rq1_model, rq1_model_lanes, rq1_model_lanes_separated)) {
    print(lmtest::coeftest(m, vcov. = sandwich::vcovHC(m, type = "HC3")))
  }
}

if (requireNamespace("patchwork", quietly = TRUE)) {
  p_lanes <- rq1_quintiles_lanes |>
    mutate(quintile_label = factor(income_quintile,
                                   levels = 1:5,
                                   labels = c("Q1 lowest", "Q2", "Q3", "Q4",
                                              "Q5 highest"))) |>
    ggplot(aes(x = quintile_label, y = mean_lanes_total_per_sqmi)) +
    geom_col(fill = "#55A868", width = 0.62) +
    labs(
      title = "Lower-income tracts have fewer bike-lane miles per square mile",
      x = "Tract median household income quintile",
      y = "Mean lane miles per square mile"
    ) +
    theme_minimal()

  p_stations + p_lanes
}

write_rerun_outputs <- FALSE
if (write_rerun_outputs) {
  dir.create(here::here("outputs", "rerun"), showWarnings = FALSE)
  write_csv(rq1_full, here::here("outputs", "rerun", "rq1_tract_table.csv"))
  write_csv(rq1_quintiles,
            here::here("outputs", "rerun", "rq1_quintile_stations.csv"))
  write_csv(rq1_quintiles_lanes,
            here::here("outputs", "rerun", "rq1_quintile_lanes.csv"))
}
