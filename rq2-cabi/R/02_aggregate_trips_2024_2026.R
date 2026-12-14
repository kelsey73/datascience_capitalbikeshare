# Aggregate Capital Bikeshare trip data (2024-2026)
# AI disclosure: See README.

library(dplyr)
library(readr)
library(stringr)
library(purrr)

if (!file.exists("run_all.R")) {
  stop("Run this script from the repository root.")
}

raw_dir <- "data/raw/cabi_trips_2024_2026"

dir.create(raw_dir, recursive = TRUE, showWarnings = FALSE)
options(timeout = 600)

months <- str_c(
  rep(2024:2026, each = 12),
  str_pad(rep(1:12, times = 3), width = 2,
          side = "left", pad = "0")
)

months <- months[months <= "202610"]


# 1. Download available monthly trip files

bucket <- "https://s3.amazonaws.com/capitalbikeshare-data/"

for (ym in months[months <= "202411"]) {
  zip_name <- str_c(ym, "-capitalbikeshare-tripdata.zip")
  csv_name <- str_c(ym, "-capitalbikeshare-tripdata.csv")
  
  zip_file <- file.path(raw_dir, zip_name)
  csv_file <- file.path(raw_dir, csv_name)
  
  if (!file.exists(zip_file) && !file.exists(csv_file)) {
    message("Downloading ", zip_name)
    
    download.file(str_c(bucket, zip_name),
                  destfile = zip_file, mode = "wb")
  }
}


# 2. Read monthly trip data

read_trip_month <- function(ym) {
  
  csv_file <- file.path(
    raw_dir, str_c(ym, "-capitalbikeshare-tripdata.csv")
  )
  
  zip_file <- file.path(
    raw_dir, str_c(ym, "-capitalbikeshare-tripdata.zip")
  )
  
  if (file.exists(csv_file)) {
    path <- csv_file
    
  } else if (file.exists(zip_file)) {
    
    tmp <- tempfile(pattern = "trips_")
    unzip(zip_file, exdir = tmp)
    
    path <- list.files(tmp, pattern = "\\.csv$",
                       recursive = TRUE, full.names = TRUE)
    
    path <- path[!str_detect(path, "__MACOSX")][1]
    
  } else {
    stop("Missing trip file for ", ym, ". See README.")
  }
  
  message("Reading ", ym)
  
  data <- read_csv(
    path,
    col_types = cols(.default = col_character()),
    progress = FALSE
  ) |>
    select(started_at, rideable_type, start_station_id,
           start_lat, start_lng, member_casual)
  
  if (!file.exists(csv_file)) {
    unlink(tmp, recursive = TRUE)
  }
  
  return(data)
}

# Use the actual trip start month
trips <- map_dfr(months, read_trip_month) |>
  mutate(month = str_sub(started_at, 1, 7)) |>
  filter(month >= "2024-01", month <= "2026-10")


# 3. Count trips by membership and bike type

count_trips <- function(data) {
  data |>
    summarize(
      trips = n(),
      member = sum(member_casual == "member"),
      casual = sum(member_casual == "casual"),
      classic = sum(rideable_type == "classic_bike"),
      electric = sum(rideable_type == "electric_bike"),
      .groups = "drop"
    )
}


# 4. Read station coordinates

stations <- read_csv(
  "data/input/cabi/cabi_stations_all.csv",
  col_types = cols(.default = col_character()),
  progress = FALSE
) |>
  distinct(station_id, .keep_all = TRUE) |>
  select(station_id, lat, lng)


# 5. Aggregate trips with a station ID

by_station <- trips |>
  filter(!is.na(start_station_id)) |>
  mutate(station_id = str_remove(start_station_id, "\\.0$")) |>
  group_by(month, station_id) |>
  count_trips() |>
  left_join(stations, by = "station_id") |>
  mutate(loc_type = "station")


# 6. Aggregate trips without a station ID
# Round coordinates to a 0.01-degree grid

by_cell <- trips |>
  filter(is.na(start_station_id),
         !is.na(start_lat),
         !is.na(start_lng)) |>
  mutate(
    lat = sprintf("%.3f", round(as.numeric(start_lat), 2)),
    lng = sprintf("%.3f", round(as.numeric(start_lng), 2))
  ) |>
  group_by(month, lat, lng) |>
  count_trips() |>
  mutate(
    loc_type = "dockless",
    station_id = NA_character_
  )


# 7. Combine and save the aggregated data

out <- bind_rows(by_cell, by_station) |>
  select(month, loc_type, station_id, lat, lng,
         trips, member, casual, classic, electric) |>
  arrange(month, loc_type, station_id, lat, lng)

write_csv(
  out,
  "data/input/cabi/trip_starts_by_location_month.csv",
  na = "",
  eol = "\r\n"
)

message("Rows: ", nrow(out))
message("Total trip starts: ", sum(out$trips))
