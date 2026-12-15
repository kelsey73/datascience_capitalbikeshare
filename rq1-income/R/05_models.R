model_data <- rq1_full |>
  filter(!is.na(median_income), !is.na(stations_per_10k)) |>
  mutate(income_10k = median_income / 10000,
         log_pop_density = log1p(pop_density_sqmi))

rq1_model <- lm(stations_per_10k ~ income_10k + log_pop_density,
                data = model_data)
rq1_model_lanes <- lm(lanes_total_per_sqmi ~ income_10k + log_pop_density,
                      data = model_data)
rq1_model_lanes_separated <- lm(lanes_separated_per_sqmi ~ income_10k +
                                  log_pop_density,
                                data = model_data)

rq1_models <- list(stations_per_10k = rq1_model,
                   lanes_total_per_sqmi = rq1_model_lanes,
                   lanes_separated_per_sqmi = rq1_model_lanes_separated)

for (m in rq1_models) print(summary(m))

if (requireNamespace("sandwich", quietly = TRUE) &&
    requireNamespace("lmtest", quietly = TRUE)) {
  for (m in rq1_models) {
    print(lmtest::coeftest(m, vcov. = sandwich::vcovHC(m, type = "HC3")))
  }
}
