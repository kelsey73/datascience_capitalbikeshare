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
