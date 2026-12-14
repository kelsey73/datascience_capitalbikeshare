# Describe historical station allocation patterns (2020-2026)
# AI disclosure: See README.

library(dplyr)
library(readr)
library(tidyr)
library(ggplot2)
library(patchwork)

if (!file.exists("run_all.R")) {
  stop("Run this script from the repository root.")
}

dir.create("output/figures", recursive = TRUE, showWarnings = FALSE)
dir.create("output/tables", recursive = TRUE, showWarnings = FALSE)


# 1. Summarize new stations by year and density group

s <- read_csv(
  "data/processed/rq2_tract_year_panel.csv",
  col_types = cols(GEOID = "c", group_start = "c")
) |>
  filter(!excluded, year >= 2020) |>
  group_by(year, g = group_start) |>
  summarize(
    n = sum(new_alloc),
    tracts = n(),
    rate = n / tracts,
    .groups = "drop"
  )


# 2. Create the summary table

tab <- s |>
  select(year, g, n) |>
  pivot_wider(
    names_from = g,
    values_from = n,
    values_fill = 0
  ) |>
  select(year, no_station = `0`, Q1, Q2, Q3, Q4) |>
  mutate(total = no_station + Q1 + Q2 + Q3 + Q4)

# Add totals across all years
tab <- bind_rows(
  mutate(tab, year = as.character(year)),
  summarize(tab, year = "2020-2026",
            across(no_station:total, sum))
)

write_csv(tab, "output/tables/rq2_new_by_year_group.csv")
print(tab)


# 3. Set colors and labels for density groups

grp_cols <- c(
  "0" = "#bdbdbd",
  Q1 = "#c6dbef",
  Q2 = "#6baed6",
  Q3 = "#2171b5",
  Q4 = "#08306b"
)

grp_lab <- c(
  "0" = "No station",
  Q1 = "Q1 (lowest)",
  Q2 = "Q2",
  Q3 = "Q3",
  Q4 = "Q4 (highest)"
)


# 4. Plot the number of new stations

p1 <- ggplot(s, aes(x = factor(year), y = n, fill = g)) +
  geom_col(width = 0.75) +
  scale_fill_manual(
    values = grp_cols,
    labels = grp_lab,
    name = "Density group\n(Jan 1 of year)"
  ) +
  labs(
    x = NULL,
    y = "New stations (excl. relocations)",
    title = "New Capital Bikeshare stations in DC by density group at the start of each year",
    subtitle = "Groups re-assigned every Jan 1: quartiles of stations per land km² among tracts with a station. 2026 = Jan-Oct."
  ) +
  theme_minimal()


# 5. Plot new stations per tract

p2 <- ggplot(s, aes(x = factor(year), y = rate, fill = g)) +
  geom_col(position = "dodge", width = 0.75) +
  scale_fill_manual(
    values = grp_cols,
    labels = grp_lab,
    guide = "none"
  ) +
  labs(
    x = NULL,
    y = "New stations per tract",
    subtitle = "Same counts divided by the number of tracts in each group that year"
  ) +
  theme_minimal()


# 6. Combine and save the plots

ggsave(
  "output/figures/rq2_new_by_start_group.png",
  p1 / p2,
  width = 9,
  height = 8,
  dpi = 200,
  bg = "white"
)
