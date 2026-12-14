# This optional script rebuilds the bike lane maps from OpenStreetMap data for Jan 1 of 2024-2026.
# It saves one map per year in data/input/osm_bike_lanes/.
# AI disclosure: see README.

library(sf)
library(tigris)
library(dplyr)
library(stringr)
options(tigris_use_cache = TRUE, timeout = 600)

RAW <- "data/raw/osm"
OUT <- "data/input/osm_bike_lanes"
dir.create(RAW, recursive = TRUE, showWarnings = FALSE)
dir.create(OUT, recursive = TRUE, showWarnings = FALSE)

snapshots <- c("2024-01-01" = "240101", "2025-01-01" = "250101", "2026-01-01" = "260101")

dc <- states(cb = TRUE, year = 2020) |> filter(STUSPS == "DC") |> st_transform(4326)

tag_keys <- c("bicycle", "cycleway", "cycleway:left", "cycleway:right", "cycleway:both",
              "cycleway:buffer", "cycleway:left:buffer", "cycleway:right:buffer",
              "cycleway:both:buffer", "cycleway:separation", "cycleway:left:separation",
              "cycleway:right:separation", "cycleway:both:separation")
car_streets <- c("motorway", "trunk", "primary", "secondary", "tertiary", "unclassified",
                 "residential", "living_street", "motorway_link", "trunk_link",
                 "primary_link", "secondary_link", "tertiary_link")

for (DATE in names(snapshots)) {
  # Download the dated extract and read its line layer
  pbf <- file.path(RAW, paste0("district-of-columbia-", snapshots[[DATE]], ".osm.pbf"))
  if (!file.exists(pbf)) {
    message("downloading ", basename(pbf))
    download.file(paste0("https://download.geofabrik.de/north-america/us/district-of-columbia/",
                         basename(pbf)), destfile = pbf, mode = "wb")
  }
  message("processing ", DATE)
  x <- st_read(pbf, layer = "lines", quiet = TRUE)
  # pull each tag out of the other_tags text, e.g. "cycleway:left"=>"lane"
  for (k in tag_keys) {
    x[[k]] <- str_match(x$other_tags, str_c('"', k, '"=>"([^"]*)"'))[, 2]
  }

  # car streets, used to tell street-side cycle tracks from off-street trails
  roads <- x |> filter(highway %in% car_streets)

  # Keep bike facilities inside DC
  x <- x |> filter(highway %in% "cycleway" | !is.na(cycleway) | !is.na(`cycleway:left`) |
                   !is.na(`cycleway:right`) | !is.na(`cycleway:both`) | bicycle %in% "designated")
  x <- suppressWarnings(st_intersection(x, st_geometry(dc)))
  x <- suppressWarnings(st_collection_extract(x, "LINESTRING"))

  # Classify each way
  sv  <- paste(x$cycleway, x$`cycleway:left`, x$`cycleway:right`, x$`cycleway:both`)
  # a lane counts as buffered if any buffer / separation tag is not "no"
  buf <- rep(FALSE, nrow(x))
  for (k in str_subset(tag_keys, "buffer|separation")) {
    buf <- buf | (!is.na(x[[k]]) & !(tolower(x[[k]]) %in% c("no", "none", "0")))
  }
  is_lane <- grepl("(^|[^a-z_])(lane|opposite_lane)([^a-z_]|$)", sv)

  # share of each cycleway's length within 66 ft of a car street (EPSG:2248, feet)
  x$rid    <- seq_len(nrow(x))
  x_ft     <- st_transform(x, 2248)
  road_buf <- st_union(st_buffer(st_transform(roads, 2248), 66))
  len_all  <- as.numeric(st_length(x_ft))
  near     <- suppressWarnings(st_intersection(x_ft[x$highway %in% "cycleway", "rid"], road_buf))
  near_len <- tapply(as.numeric(st_length(near)), near$rid, sum)
  share    <- ifelse(x$highway %in% "cycleway",
                     coalesce(as.numeric(near_len[as.character(x$rid)]), 0) / len_all, NA)

  x$facility <- case_when(
    x$highway %in% "cycleway" & share >= 0.6                          ~ "protected_lane",
    x$highway %in% "cycleway"                                         ~ "offstreet_trail",
    grepl("track", sv)                                                ~ "protected_lane",
    is_lane & buf                                                     ~ "buffered_lane",
    is_lane                                                           ~ "conventional_lane",
    grepl("shared_lane|share_busway", sv)                             ~ "shared_lane",
    x$highway %in% c("path", "footway") & x$bicycle %in% "designated" ~ "offstreet_trail",
    TRUE                                                              ~ "other"
  )
  x <- x[x$facility != "other", ]   # "no", "separate", ... (avoids double counting)

  x$group <- case_when(
    x$facility %in% c("protected_lane", "offstreet_trail")  ~ "separated",
    x$facility %in% c("buffered_lane", "conventional_lane") ~ "painted",
    x$facility == "shared_lane"                             ~ "shared"
  )
  x$miles <- as.numeric(st_length(st_transform(x, 2248))) / 5280   # centerline miles
  x$snapshot_date <- DATE

  # Save
  st_write(x, file.path(OUT, paste0("osm_bike_lanes_", DATE, ".geojson")),
           delete_dsn = TRUE, quiet = TRUE)
  summary_tbl <- x |> st_drop_geometry() |> group_by(group, facility) |>
    summarise(n_ways = n(), miles = round(sum(miles), 1), .groups = "drop") |>
    arrange(desc(miles))
  print(summary_tbl)
  write.csv(summary_tbl, file.path(OUT, paste0("osm_bike_lanes_", DATE, "_summary.csv")),
            row.names = FALSE)
}
