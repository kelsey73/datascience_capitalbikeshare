# Download raw data for the Capital Bikeshare analysis
# AI disclosure: See README.

library(readr)
library(stringr)
library(sf)
library(tigris)
library(tidycensus)

# Set up folders
if (!file.exists("run_all.R")) {
  stop("Run this script from the repository root.")
}

folders <- c("data/raw/cabi_trips",
             "data/raw/tracts",
             "data/raw/lodes",
             "data/input/acs")

for (folder in folders) {
  dir.create(folder, recursive = TRUE, showWarnings = FALSE)
}

options(timeout = 600)


# 1. Capital Bikeshare trip data (2019-2023)

months <- str_c(
  rep(2019:2023, each = 12),
  str_pad(rep(1:12, times = 5),
          width = 2, side = "left", pad = "0")
)

bucket <- "https://s3.amazonaws.com/capitalbikeshare-data/"

for (ym in months) {
  zip_name <- str_c(ym, "-capitalbikeshare-tripdata.zip")
  dest <- file.path("data/raw/cabi_trips", zip_name)
  
  if (!file.exists(dest)) {
    message("Downloading ", zip_name)
    download.file(str_c(bucket, zip_name),
                  destfile = dest, mode = "wb")
  }
}


# 2. DC census tract boundaries (2020)

tract_file <- "data/raw/tracts/dc_tracts_2020.gpkg"

if (!file.exists(tract_file)) {
  dc_tracts <- tracts(state = "DC", year = 2020,
                      progress_bar = FALSE)
  
  st_write(dc_tracts, tract_file, quiet = TRUE)
}


# 3. LODES employment data (2022 and 2023)

lodes_url <- "https://lehd.ces.census.gov/data/lodes/LODES8/dc/wac/"

for (yr in c(2022, 2023)) {
  lodes_name <- str_c("dc_wac_S000_JT00_", yr, ".csv.gz")
  dest <- file.path("data/raw/lodes", lodes_name)
  
  if (!file.exists(dest)) {
    message("Downloading ", lodes_name)
    download.file(str_c(lodes_url, lodes_name),
                  destfile = dest, mode = "wb")
  }
}


# 4. ACS 5-year estimates

acs_vars <- c(
  income      = "B19013_001",
  pop         = "B01003_001",
  age         = "B01002_001",
  hh          = "B11001_001",
  no_car_own  = "B25044_003",
  no_car_rent = "B25044_010",
  workers     = "B08301_001",
  transit     = "B08301_010",
  bike        = "B08301_018",
  white       = "B02001_002",
  black       = "B02001_003"
)

acs_files <- c(
  "2023" = "data/input/acs/acs_2019_2023_dc_tracts.csv",
  "2024" = "data/input/acs/acs_2020_2024_dc_tracts.csv"
)

# Only download ACS data if the files are missing
for (yr in names(acs_files)) {
  dest <- acs_files[[yr]]
  
  if (!file.exists(dest)) {
    api_key <- Sys.getenv("CENSUS_API_KEY")
    
    if (api_key == "") {
      stop("A Census API key is required. See README.")
    }
    
    acs <- get_acs(
      geography = "tract",
      state = "DC",
      variables = acs_vars,
      year = as.integer(yr),
      survey = "acs5",
      output = "wide",
      key = api_key
    )
    
    write_csv(acs, dest)
  }
}

message("raw data ready")
