rq1_dir <- if (dir.exists("rq1-income")) "rq1-income" else "."
write_rerun_outputs <- FALSE

scripts <- c(
  "01_load_data.R",
  "02_stations_by_tract.R",
  "03_lanes_by_tract.R",
  "04_income_quintiles.R",
  "05_models.R",
  "06_figures.R",
  "07_save_outputs.R"
)

for (s in scripts) {
  message("Running ", s)
  source(file.path(rq1_dir, "R", s))
}
