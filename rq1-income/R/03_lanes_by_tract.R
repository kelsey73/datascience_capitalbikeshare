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
