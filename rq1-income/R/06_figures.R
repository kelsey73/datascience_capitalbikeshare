quintile_labels <- c("Q1 lowest", "Q2", "Q3", "Q4", "Q5 highest")

p_stations <- rq1_quintiles |>
  mutate(quintile_label = factor(income_quintile, levels = 1:5,
                                 labels = quintile_labels)) |>
  ggplot(aes(x = quintile_label, y = mean_stations_per_10k)) +
  geom_col(fill = "#4C72B0", width = 0.62) +
  geom_text(aes(label = round(mean_stations_per_10k, 2)), vjust = -0.4) +
  labs(
    title = "Lower-income tracts have fewer Capital Bikeshare stations per resident",
    x = "Tract median household income quintile",
    y = "Mean stations per 10,000 residents"
  ) +
  theme_minimal()

p_lanes <- rq1_quintiles_lanes |>
  mutate(quintile_label = factor(income_quintile, levels = 1:5,
                                 labels = quintile_labels)) |>
  ggplot(aes(x = quintile_label, y = mean_lanes_total_per_sqmi)) +
  geom_col(fill = "#55A868", width = 0.62) +
  geom_text(aes(label = round(mean_lanes_total_per_sqmi, 2)), vjust = -0.4) +
  labs(
    title = "Lower-income tracts have fewer bike-lane miles per square mile",
    x = "Tract median household income quintile",
    y = "Mean lane miles per square mile"
  ) +
  theme_minimal()

p_map <- tracts_p |>
  left_join(rq1_full |> select(GEOID, stations_per_10k), by = "GEOID") |>
  ggplot(aes(fill = stations_per_10k)) +
  geom_sf(color = "white", linewidth = 0.1) +
  scale_fill_viridis_c(option = "mako", na.value = "grey85",
                       limits = c(0, 30), oob = scales::squish) +
  labs(
    title = "Capital Bikeshare stations per 10,000 residents, by census tract",
    fill = "Stations per 10,000 residents"
  ) +
  theme_void()

print(p_map)

if (requireNamespace("patchwork", quietly = TRUE)) {
  print(patchwork::wrap_plots(p_stations, p_lanes, nrow = 1))
} else {
  print(p_stations)
  print(p_lanes)
}
