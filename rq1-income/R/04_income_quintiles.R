income_breaks <- quantile(rq1_full$median_income,
                          probs = seq(0, 1, 0.2), na.rm = TRUE)

rq1_by_quintile <- rq1_full |>
  filter(!is.na(median_income)) |>
  mutate(income_quintile = cut(median_income, breaks = income_breaks,
                               include.lowest = TRUE, labels = FALSE))

rq1_quintiles <- rq1_by_quintile |>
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

rq1_quintiles_lanes <- rq1_by_quintile |>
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

print(knitr::kable(rq1_quintiles, digits = 2))
print(knitr::kable(rq1_quintiles_lanes, digits = 2))
