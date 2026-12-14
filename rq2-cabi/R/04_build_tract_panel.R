# Build the census tract-year station panel (2019-2026)
# AI disclosure: See README.

library(sf)
library(dplyr)
library(readr)
library(tidyr)
library(stringr)
library(purrr)

if (!file.exists("run_all.R")) {
  stop("Run this script from the repository root.")
}

YEARS <- 2019:2026
LAST_MONTH <- "2026-10"
CRS_M <- 26985
RELOC_M <- 150
RELOC_MONTHS <- 6

# 1. Prepare census tract data

tr <- st_read("data/raw/tracts/dc_tracts_2020.gpkg",
              quiet = TRUE) |>
  select(GEOID, ALAND) |>
  mutate(
    GEOID = as.character(GEOID),
    land_km2 = as.numeric(ALAND) / 1e6
  ) |>
  st_transform(crs = CRS_M)

acs <- read_csv(
  "data/input/acs/acs_2020_2024_dc_tracts.csv",
  col_types = cols(GEOID = col_character()),
  progress = FALSE
) |>
  select(GEOID, popE, hhE)

# Exclude the National Mall and tracts with fewer than 100 households
tr <- left_join(tr, acs, by = "GEOID") |>
  mutate(
    excluded = GEOID == "11001980000" |
      replace_na(hhE, 0) < 100
  )

tr_df <- st_drop_geometry(tr)


# 2. Match stations to census tracts

st <- read_csv(
  "data/processed/rq2_station_history.csv",
  col_types = cols(station_id = col_character()),
  progress = FALSE
) |>
  filter(!suspect, !is.na(lat))

gst <- st_as_sf(st, coords = c("lng", "lat"),
                crs = 4326, remove = FALSE) |>
  st_transform(crs = CRS_M) |>
  st_join(select(tr, GEOID), left = FALSE)

# Convert dates to numeric months for comparison
gst <- gst |>
  mutate(
    f = as.integer(str_sub(first_month, 1, 4)) * 12 +
      as.integer(str_sub(first_month, 6, 7)),
    l = as.integer(str_sub(last_month, 1, 4)) * 12 +
      as.integer(str_sub(last_month, 6, 7))
  )

end <- as.integer(str_sub(LAST_MONTH, 1, 4)) * 12 +
  as.integer(str_sub(LAST_MONTH, 6, 7))


# 3. Identify likely station relocations

# Create a 150-meter buffer around stations that closed
closed_buf <- gst |>
  filter(l < end) |>
  select(closed_id = station_id, closed_l = l) |>
  st_buffer(dist = RELOC_M)

# Match new stations to nearby closures within six months
reloc_ids <- gst |>
  filter(!left_censored) |>
  select(station_id, f) |>
  st_join(closed_buf, left = FALSE) |>
  st_drop_geometry() |>
  filter(
    abs(closed_l - f) <= RELOC_MONTHS,
    closed_id != station_id
  ) |>
  distinct(station_id)

gst_df <- gst |>
  st_drop_geometry() |>
  mutate(likely_relocation = station_id %in% reloc_ids$station_id) |>
  select(-f, -l)

write_csv(gst_df, "data/processed/rq2_station_tract.csv")


# 4. Calculate annual station counts

one_year <- function(y) {
  jan <- str_c(y, "-01")
  
  # Stations active in January
  stock <- gst_df |>
    filter(first_month <= jan, last_month >= jan) |>
    count(GEOID, name = "stock_start")
  
  # Stations first observed during the year
  opened <- gst_df |>
    filter(str_sub(first_month, 1, 4) == y, !left_censored)
  
  # New allocations excluding likely relocations
  alloc <- opened |>
    filter(!likely_relocation) |>
    count(GEOID, name = "new_alloc")
  
  closed <- gst_df |>
    filter(
      str_sub(last_month, 1, 4) == y,
      last_month < LAST_MONTH
    ) |>
    count(GEOID, name = "closed")
  
  tibble(GEOID = tr_df$GEOID, year = y) |>
    left_join(stock, by = "GEOID") |>
    left_join(count(opened, GEOID, name = "new"), by = "GEOID") |>
    left_join(alloc, by = "GEOID") |>
    left_join(closed, by = "GEOID")
}

pan <- map_dfr(YEARS, one_year) |>
  replace_na(list(
    stock_start = 0L,
    new = 0L,
    new_alloc = 0L,
    closed = 0L
  )) |>
  left_join(tr_df, by = "GEOID") |>
  mutate(
    partial_year = year %in% c(2019, 2026),
    density_start = stock_start / land_km2,
    density_pop_start = stock_start / (popE / 1000)
  )


# 5. Assign station density groups

quartile_group <- function(x) {
  r <- row_number(x)
  
  case_when(
    r <= quantile(r, 0.25) ~ "Q1",
    r <= quantile(r, 0.50) ~ "Q2",
    r <= quantile(r, 0.75) ~ "Q3",
    TRUE ~ "Q4"
  )
}

# Recalculate density quartiles each year
g_start <- pan |>
  filter(!excluded, stock_start > 0) |>
  group_by(year) |>
  mutate(q = quartile_group(density_start)) |>
  ungroup() |>
  select(GEOID, year, q)

pan <- pan |>
  left_join(g_start, by = c("GEOID", "year")) |>
  mutate(
    group_start = case_when(
      excluded ~ "excluded",
      stock_start == 0 ~ "0",
      TRUE ~ q
    )
  ) |>
  select(-q)


# 6. Construct the October 2026 baseline

act <- gst_df |>
  filter(last_month == LAST_MONTH)

base <- tr_df |>
  left_join(
    count(act, GEOID, name = "stations_2026_10"),
    by = "GEOID"
  ) |>
  replace_na(list(stations_2026_10 = 0L)) |>
  mutate(
    density_km2 = stations_2026_10 / land_km2,
    density_per_1k_pop = stations_2026_10 / (popE / 1000)
  )

g_base <- base |>
  filter(!excluded, stations_2026_10 > 0) |>
  mutate(
    qa = quartile_group(density_km2),
    qp = quartile_group(density_per_1k_pop)
  ) |>
  select(GEOID, qa, qp)

base <- base |>
  left_join(g_base, by = "GEOID") |>
  mutate(
    group_area = case_when(
      excluded ~ "excluded",
      stations_2026_10 == 0 ~ "0",
      TRUE ~ qa
    ),
    group_pop = case_when(
      excluded ~ "excluded",
      stations_2026_10 == 0 ~ "0",
      TRUE ~ qp
    )
  ) |>
  select(-qa, -qp)

write_csv(base, "data/processed/rq2_tract_baseline_2026.csv")

# Add the baseline groups to the panel
pan <- pan |>
  left_join(
    select(base, GEOID,
           baseline_group_area = group_area,
           baseline_group_pop = group_pop),
    by = "GEOID"
  ) |>
  select(
    GEOID, year, partial_year, excluded, land_km2, popE, hhE,
    stock_start, new, new_alloc, closed, density_start,
    density_pop_start, group_start,
    baseline_group_area, baseline_group_pop
  ) |>
  arrange(GEOID, year)

write_csv(pan, "data/processed/rq2_tract_year_panel.csv")


# 7. Summarize allocations by October 2026 density group

sm <- pan |>
  filter(!excluded) |>
  group_by(baseline_group_area, year) |>
  summarize(
    tracts = length(unique(GEOID)),
    new = sum(new),
    new_alloc = sum(new_alloc),
    closed = sum(closed),
    .groups = "drop"
  ) |>
  mutate(new_alloc_per_tract = new_alloc / tracts)

write_csv(sm, "data/processed/rq2_group_year_summary.csv")

message("stations in DC tracts: ", nrow(gst_df),
        " | likely relocations: ", sum(gst_df$likely_relocation),
        " | tracts: ", nrow(tr_df),
        " | excluded: ", sum(tr_df$excluded))
