# Reconstruct Capital Bikeshare station history (2019-2026)
# AI disclosure: See README.

library(dplyr)
library(readr)
library(stringr)
library(tidyr)

if (!file.exists("run_all.R")) {
  stop("Run this script from the repository root.")
}

dir.create("data/processed", recursive = TRUE, showWarnings = FALSE)

months <- str_c(
  rep(2019:2023, each = 12),
  str_pad(rep(1:12, times = 5), width = 2,
          side = "left", pad = "0")
)


# 1. Read monthly trip data

read_month <- function(ym) {
  zip_file <- file.path(
    "data/raw/cabi_trips",
    str_c(ym, "-capitalbikeshare-tripdata.zip")
  )
  
  if (!file.exists(zip_file)) {
    stop("Missing file: ", zip_file)
  }
  
  tmp <- file.path(tempdir(), ym)
  unzip(zip_file, exdir = tmp)
  
  csv <- list.files(tmp, pattern = "\\.csv$",
                    recursive = TRUE, full.names = TRUE)
  csv <- csv[!str_detect(csv, "__MACOSX")][1]
  
  df <- read_csv(csv,
                 col_types = cols(.default = col_character()),
                 na = "", progress = FALSE)
  
  unlink(tmp, recursive = TRUE)
  
  # Older trip files do not contain coordinates
  if ("Start station number" %in% names(df)) {
    out <- tibble(
      station_id = df$`Start station number`,
      station_name = df$`Start station`,
      lat = NA_real_,
      lng = NA_real_,
      use_xy = FALSE
    )
  } else {
    out <- tibble(
      station_id = df$start_station_id,
      station_name = df$start_station_name,
      lat = as.numeric(df$start_lat),
      lng = as.numeric(df$start_lng),
      use_xy = df$rideable_type %in% c("classic_bike", "docked_bike")
    )
  }
  
  out |>
    filter(!is.na(station_id)) |>
    mutate(
      station_id = str_remove(station_id, "^\\s+"),
      station_id = str_remove(station_id, "\\s+$"),
      station_id = str_remove(station_id, "\\.0$"),
      month = str_c(str_sub(ym, 1, 4), "-", str_sub(ym, 5, 6))
    )
}


# 2. Summarize trips from 2019 to 2023

cnt <- vector("list", length(months))
xy <- vector("list", length(months))
nms <- vector("list", length(months))

for (i in seq_along(months)) {
  d <- read_month(months[i])
  
  cnt[[i]] <- count(d, station_id, month, name = "trips")
  
  # Most common station name in each month
  nms[[i]] <- d |>
    filter(!is.na(station_name)) |>
    count(station_id, month, station_name) |>
    group_by(station_id, month) |>
    slice(which.max(n)) |>
    ungroup() |>
    select(station_id, month, station_name)
  
  # Coordinates from classic and docked bikes
  xy[[i]] <- d |>
    filter(use_xy, !is.na(lat), !is.na(lng)) |>
    select(station_id, lat, lng)
  
  message(months[i], ": ", nrow(d), " trip starts with a station id")
}

old <- bind_rows(cnt)


# 3. Add trip data from 2024 to October 2026

new <- read_csv(
  "data/input/cabi/trip_starts_by_location_month.csv",
  col_types = cols(station_id = col_character(),
                   month = col_character()),
  progress = FALSE
) |>
  filter(loc_type == "station", !is.na(station_id)) |>
  mutate(station_id = str_remove(station_id, "\\.0$"))

new_cnt <- new |>
  group_by(station_id, month) |>
  summarize(trips = sum(trips), .groups = "drop")

station_month <- bind_rows(old, new_cnt) |>
  group_by(station_id, month) |>
  summarize(trips = sum(trips), .groups = "drop") |>
  arrange(station_id, month)

write_csv(
  station_month,
  "data/processed/rq2_station_month_starts_2019_2026.csv"
)


# 4. Estimate station coordinates

# Trip-weighted mean from recent data
c_new <- new |>
  group_by(station_id) |>
  summarize(
    lat_new = sum(lat * trips, na.rm = TRUE) / sum(trips),
    lng_new = sum(lng * trips, na.rm = TRUE) / sum(trips),
    .groups = "drop"
  )

# Median coordinates from historical data
c_old <- bind_rows(xy) |>
  group_by(station_id) |>
  summarize(
    lat_old = median(lat),
    lng_old = median(lng),
    .groups = "drop"
  )

coords <- full_join(c_new, c_old, by = "station_id") |>
  mutate(
    coord_source = if_else(!is.na(lat_new),
                           "trips_2024_2026",
                           "trips_2020_2023"),
    lat = if_else(is.na(lat_new), lat_old, lat_new),
    lng = if_else(is.na(lng_new), lng_old, lng_new)
  ) |>
  select(station_id, lat, lng, coord_source)


# 5. Identify station names

nm <- bind_rows(nms) |>
  arrange(station_id, month) |>
  group_by(station_id) |>
  slice(n()) |>
  ungroup() |>
  select(station_id, station_name)

allst <- read_csv(
  "data/input/cabi/cabi_stations_all.csv",
  col_types = cols(station_id = col_character()),
  progress = FALSE
) |>
  distinct(station_id, .keep_all = TRUE) |>
  select(station_id, name_all = station_name)

nm <- full_join(nm, allst, by = "station_id") |>
  mutate(station_name = if_else(is.na(station_name),
                                name_all, station_name)) |>
  select(station_id, station_name)


# 6. Build station history

# First and last observed months proxy for opening and closing dates
history <- station_month |>
  group_by(station_id) |>
  summarize(
    first_month = min(month),
    last_month = max(month),
    active_months = length(unique(month)),
    total_trips = sum(trips),
    .groups = "drop"
  ) |>
  left_join(nm, by = "station_id") |>
  left_join(coords, by = "station_id") |>
  mutate(
    left_censored = first_month == "2019-01",
    right_censored = last_month == "2026-10",
    name_low = str_to_lower(replace_na(station_name, "")),
    
    # Flag potentially invalid stations
    suspect = !str_detect(station_id, "^[0-9]{5}$") |
      str_detect(name_low, "disabled|tech office|test|warehouse") |
      (total_trips < 30 & last_month < "2026-07")
  ) |>
  select(-name_low)

write_csv(history, "data/processed/rq2_station_history.csv")

message("stations: ", nrow(history),
        " | missing coordinates: ", sum(is.na(history$lat)),
        " | suspect: ", sum(history$suspect))
