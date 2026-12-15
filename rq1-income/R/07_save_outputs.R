if (!exists("rq1_dir")) {
  rq1_dir <- if (dir.exists("rq1-income")) "rq1-income" else "."
}

if (isTRUE(get0("write_rerun_outputs", ifnotfound = FALSE))) {
  rerun_dir <- file.path(rq1_dir, "output", "rerun")
  dir.create(rerun_dir, showWarnings = FALSE, recursive = TRUE)
  write_csv(rq1_full, file.path(rerun_dir, "rq1_tract_table.csv"))
  write_csv(rq1_quintiles, file.path(rerun_dir, "rq1_quintile_stations.csv"))
  write_csv(rq1_quintiles_lanes, file.path(rerun_dir, "rq1_quintile_lanes.csv"))
  ggsave(file.path(rerun_dir, "rq1_map_stations_per_10k.png"), p_map,
         width = 8, height = 7, dpi = 200, bg = "white")
}
