# This script compares linear regression, Lasso and random forest and uses the best one to forecast new stations in 2027.
# It saves the tables in output/tables/ and the charts in output/figures/.
# AI disclosure: see README.

library(tidyverse)
library(tidymodels)
library(patchwork)

set.seed(2027)

# Load data
pan <- read_csv("data/processed/rq2_model_panel.csv",
                col_types = cols(GEOID = "c", group_start = "c")) |>
  filter(!excluded, year >= 2020)

# fill missing ACS values with the median
pan <- pan |>
  mutate(share_no_car = replace_na(share_no_car, median(share_no_car[year <= 2026], na.rm = TRUE)),
         share_transit = replace_na(share_transit, median(share_transit[year <= 2026], na.rm = TRUE)),
         share_bike = replace_na(share_bike, median(share_bike[year <= 2026], na.rm = TRUE)),
         share_black = replace_na(share_black, median(share_black[year <= 2026], na.rm = TRUE)),
         med_incomeE = replace_na(med_incomeE, median(med_incomeE[year <= 2026], na.rm = TRUE)),
         med_ageE = replace_na(med_ageE, median(med_ageE[year <= 2026], na.rm = TRUE)))

# Outcome and predictors
# 2026 only has Jan-Oct, so we scale it to 12 months for training
pan <- pan |>
  mutate(group = group_start,
         y = new_alloc,
         y_annual = if_else(year == 2026, new_alloc * 12 / 10, new_alloc),
         test_scale = if_else(year == 2026, 10 / 12, 1),
         group_Q1 = if_else(group == "Q1", 1, 0),
         group_Q2 = if_else(group == "Q2", 1, 0),
         group_Q3 = if_else(group == "Q3", 1, 0),
         group_Q4 = if_else(group == "Q4", 1, 0),
         log_dist_nearest = log(dist_nearest_km),
         new_lag1 = new_alloc_lag1,
         log_density_start = log1p(density_start),
         log_lane_separated = log1p(lane_mi_separated_km2),
         log_lane_painted = log1p(lane_mi_painted_km2),
         log_lane_shared = log1p(lane_mi_shared_km2),
         log_pop_km2 = log(pop_km2),
         log_jobs_km2 = log(jobs_km2),
         log_income = log(med_incomeE),
         med_age = med_ageE)

train <- filter(pan, year <= 2024)
test <- filter(pan, year %in% 2025:2026)
full <- filter(pan, year <= 2026)
new_2027 <- filter(pan, year == 2027)

# Model formula and models
model_formula <- y_annual ~ group_Q1 + group_Q2 + group_Q3 + group_Q4 +
  log_dist_nearest + new_lag1 + stock_start + log_density_start +
  log_lane_separated + log_lane_painted + log_lane_shared + log_pop_km2 +
  log_jobs_km2 + share_no_car + share_transit + share_bike + share_black +
  log_income + med_age

lm_mod <- linear_reg() |>
  set_engine("lm")
lasso_mod <- linear_reg(penalty = tune(), mixture = 1) |>
  set_engine("glmnet")
rf_mod <- rand_forest(trees = 500, min_n = 10) |>
  set_mode("regression") |>
  set_engine("ranger", importance = "impurity")

lasso_grid <- grid_regular(penalty(range = c(-4, 0)), levels = 50)
my_metrics <- metric_set(rmse, mae)

# Step 1: train on 2020-2024, test on 2025-2026
# linear regression
rec <- recipe(model_formula, data = train) |> step_normalize(all_predictors())
lm_fit <- workflow() |> add_recipe(rec) |> add_model(lm_mod) |> fit(data = train)

# Lasso: choose the penalty with 5-fold cross-validation
rec <- recipe(model_formula, data = train) |> step_normalize(all_predictors())
lasso_wf <- workflow() |> add_recipe(rec) |> add_model(lasso_mod)
folds <- vfold_cv(train, v = 5)
lasso_tune <- tune_grid(lasso_wf, resamples = folds, grid = lasso_grid,
                metrics = metric_set(rmse))
lasso_fit <- lasso_wf |>
  finalize_workflow(select_best(lasso_tune, metric = "rmse")) |>
  fit(data = train)

# random forest
rec <- recipe(model_formula, data = train) |> step_normalize(all_predictors())
rf_fit <- workflow() |> add_recipe(rec) |> add_model(rf_mod) |> fit(data = train)

test_pred <- bind_rows(
  mutate(test, model = "Linear regression", pred = predict(lm_fit, new_data = test)$.pred),
  mutate(test, model = "Lasso", pred = predict(lasso_fit, new_data = test)$.pred),
  mutate(test, model = "Random forest", pred = predict(rf_fit, new_data = test)$.pred)) |>
  mutate(pred = if_else(pred < 0, 0, pred) * test_scale)   # no negative counts; 2026 back to 10 months

test_errors <- test_pred |>
  group_by(model) |>
  my_metrics(truth = y, estimate = pred) |>
  select(model, .metric, .estimate) |>
  pivot_wider(names_from = .metric, values_from = .estimate)

test_totals <- test_pred |>
  group_by(model) |>
  summarize(q4_actual = sum(y[group == "Q4"]), q4_pred = sum(pred[group == "Q4"]),
            dc_actual = sum(y), dc_pred = sum(pred))

# Step 2: choose the model with the lowest test RMSE
metrics <- left_join(test_errors, test_totals, by = "model") |>
  mutate(q4_abs_error = abs(q4_pred - q4_actual)) |>
  arrange(rmse)
best <- metrics$model[1]
metrics <- mutate(metrics, selected = model == best)
write_csv(metrics, "output/tables/rq2_test_metrics.csv")

# Step 3: refit on 2020-2026 and predict 2027
# linear regression
rec <- recipe(model_formula, data = full) |> step_normalize(all_predictors())
lm_final <- workflow() |> add_recipe(rec) |> add_model(lm_mod) |> fit(data = full)

# Lasso: choose the penalty with 5-fold cross-validation
rec <- recipe(model_formula, data = full) |> step_normalize(all_predictors())
lasso_wf <- workflow() |> add_recipe(rec) |> add_model(lasso_mod)
folds <- vfold_cv(full, v = 5)
lasso_tune <- tune_grid(lasso_wf, resamples = folds, grid = lasso_grid,
                metrics = metric_set(rmse))
lasso_final <- lasso_wf |>
  finalize_workflow(select_best(lasso_tune, metric = "rmse")) |>
  fit(data = full)

# random forest
rec <- recipe(model_formula, data = full) |> step_normalize(all_predictors())
rf_final <- workflow() |> add_recipe(rec) |> add_model(rf_mod) |> fit(data = full)

tract_fc <- tibble(GEOID = new_2027$GEOID,
                   group_2027 = new_2027$group,
                   lr = predict(lm_final, new_data = new_2027)$.pred,
                   lasso = predict(lasso_final, new_data = new_2027)$.pred,
                   rf = predict(rf_final, new_data = new_2027)$.pred) |>
  mutate(lr = if_else(lr < 0, 0, lr),
         lasso = if_else(lasso < 0, 0, lasso),
         rf = if_else(rf < 0, 0, rf)) |>
  arrange(desc(lasso))
write_csv(tract_fc, "output/tables/rq2_forecast_2027_tracts.csv")

# Lasso coefficients and random forest importance
lasso_tab <- lasso_final |>
  extract_fit_parsnip() |>
  tidy() |>
  mutate(selected = estimate != 0 & term != "(Intercept)")
write_csv(lasso_tab, "output/tables/rq2_lasso_coefs.csv")

rf_importance <- extract_fit_parsnip(rf_final)$fit$variable.importance
rf_imp <- tibble(variable = names(rf_importance), importance = rf_importance) |>
  arrange(desc(importance))
write_csv(rf_imp, "output/tables/rq2_rf_importance.csv")

# Step 4: cross-validation by year
# for each year Y, train on the years before Y and predict Y
cv <- tibble()
for (Y in 2022:2026) {
  cv_train <- filter(pan, year < Y)
  cv_test <- filter(pan, year == Y)

  # linear regression
  rec <- recipe(model_formula, data = cv_train) |> step_normalize(all_predictors())
  lm_cv <- workflow() |> add_recipe(rec) |> add_model(lm_mod) |> fit(data = cv_train)

  # Lasso: choose the penalty with 5-fold cross-validation
  rec <- recipe(model_formula, data = cv_train) |> step_normalize(all_predictors())
  lasso_wf <- workflow() |> add_recipe(rec) |> add_model(lasso_mod)
  cv_folds5 <- vfold_cv(cv_train, v = 5)
  cv_tune <- tune_grid(lasso_wf, resamples = cv_folds5, grid = lasso_grid,
                  metrics = metric_set(rmse))
  lasso_cv <- lasso_wf |>
    finalize_workflow(select_best(cv_tune, metric = "rmse")) |>
    fit(data = cv_train)

  # random forest
  rec <- recipe(model_formula, data = cv_train) |> step_normalize(all_predictors())
  rf_cv <- workflow() |> add_recipe(rec) |> add_model(rf_mod) |> fit(data = cv_train)

  cv <- bind_rows(
    cv,
    mutate(cv_test, model = "Linear regression", pred_annual = predict(lm_cv, new_data = cv_test)$.pred),
    mutate(cv_test, model = "Lasso", pred_annual = predict(lasso_cv, new_data = cv_test)$.pred),
    mutate(cv_test, model = "Random forest", pred_annual = predict(rf_cv, new_data = cv_test)$.pred))
}
cv <- cv |>
  mutate(pred_annual = if_else(pred_annual < 0, 0, pred_annual),
         pred_period = pred_annual * test_scale)

tract_metrics <- cv |>
  group_by(model) |>
  my_metrics(truth = y, estimate = pred_period) |>
  select(model, .metric, .estimate)
write_csv(tract_metrics, "output/tables/rq2_cv_tract_metrics.csv")

# yearly totals and errors (error = actual - predicted)
cv_folds <- cv |>
  group_by(model, year) |>
  summarize(q4_actual = sum(y_annual[group == "Q4"]),
            q4_pred = sum(pred_annual[group == "Q4"]),
            dc_actual = sum(y_annual),
            dc_pred = sum(pred_annual)) |>
  ungroup() |>
  mutate(q4_error = q4_actual - q4_pred,
         dc_error = dc_actual - dc_pred)
write_csv(cv_folds, "output/tables/rq2_cv_folds.csv")

# 2027 forecast and likely range = forecast + smallest / largest CV error
fc_long <- tract_fc |>
  pivot_longer(cols = c(lr, lasso, rf), names_to = "model", values_to = "pred") |>
  mutate(model = case_when(model == "lr" ~ "Linear regression",
                           model == "lasso" ~ "Lasso",
                           model == "rf" ~ "Random forest"))

fc_q4 <- fc_long |>
  filter(group_2027 == "Q4") |>
  group_by(model) |>
  summarize(tracts = n(), predicted = sum(pred)) |>
  mutate(area = "Q4 tracts")
fc_dc <- fc_long |>
  group_by(model) |>
  summarize(tracts = n(), predicted = sum(pred)) |>
  mutate(area = "All DC")

cv_range <- cv_folds |>
  group_by(model) |>
  summarize(q4_min = min(q4_error), q4_max = max(q4_error),
            dc_min = min(dc_error), dc_max = max(dc_error))

fc <- bind_rows(fc_q4, fc_dc) |>
  left_join(cv_range, by = "model") |>
  mutate(selected = model == best,
         cv_min_error = if_else(area == "Q4 tracts", q4_min, dc_min),
         cv_max_error = if_else(area == "Q4 tracts", q4_max, dc_max),
         range_lo = if_else(predicted + cv_min_error < 0, 0, predicted + cv_min_error),
         range_hi = predicted + cv_max_error) |>
  arrange(factor(model, levels = c("Linear regression", "Lasso", "Random forest")),
          desc(area)) |>
  select(area, model, selected, tracts, predicted, cv_min_error, cv_max_error, range_lo, range_hi)
write_csv(fc, "output/tables/rq2_forecast_2027.csv")

# Figures
pa <- metrics |>
  pivot_longer(cols = c(rmse, mae), names_to = "metric") |>
  ggplot(aes(x = metric, y = value, fill = model)) +
  geom_col(position = "dodge") +
  labs(x = NULL, y = "Error per tract-year", fill = NULL,
       title = "Test error, 2025-2026 (trained on 2020-2024)") +
  theme_minimal()

pb <- rf_imp |>
  slice(1:10) |>
  ggplot(aes(x = importance, y = reorder(variable, importance))) +
  geom_col() +
  labs(x = "Importance (impurity)", y = NULL, title = "Random forest: top 10 variables") +
  theme_minimal()

pc <- lasso_tab |>
  filter(selected) |>
  ggplot(aes(x = estimate, y = reorder(term, estimate))) +
  geom_col() +
  labs(x = "Coefficient (normalized predictors)", y = NULL, title = "Lasso: variables kept") +
  theme_minimal()

ggsave("output/figures/rq2_models.png", pa / (pb + pc),
       width = 12, height = 9, dpi = 200, bg = "white")

cv_plot <- cv_folds |>
  filter(model == best) |>
  select(year, q4_actual, q4_pred, dc_actual, dc_pred) |>
  pivot_longer(cols = -year, names_to = c("area", "what"), names_sep = "_") |>
  mutate(area = if_else(area == "q4", "High-density (Q4) tracts", "All DC"),
         what = if_else(what == "actual", "Actual", "Predicted"))

g <- ggplot(cv_plot, aes(x = factor(year), y = value, fill = what)) +
  geom_col(position = "dodge") +
  facet_wrap(~ area, scales = "free_y") +
  labs(x = "Year predicted (model trained only on the years before it)",
       y = "New stations", fill = NULL,
       title = "Cross-validation by year (Lasso)") +
  theme_minimal()

ggsave("output/figures/rq2_cv.png", g, width = 10, height = 4.8, dpi = 200, bg = "white")

metrics
filter(fc, selected)
