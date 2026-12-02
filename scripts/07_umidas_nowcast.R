# ==============================================================================
# Script: 07_umidas_nowcast.R
# Purpose: Point 3 - Intra-Quarter Information Flow (Month 1 -> Month 2 -> Month 3)
#          and the Sequential Precision (RMSE Reduction) Curve.
# Inputs:  data/processed/df_activity_index.rds
#          data/processed/gdp_quarterly_clean.rds
# Outputs: output/plot_intraquarter_rmse.png
# ==============================================================================

library(tidyverse)
library(lubridate)

# 1. Load Processed Datasets
df_activity <- readRDS("data/processed/df_activity_index.rds")
df_gdp      <- readRDS("data/processed/gdp_quarterly_clean.rds")

# 2. Reshape Monthly Activity Index to Intra-Quarter Layout (m1, m2, m3)
df_intraquarter <- df_activity %>%
  mutate(
    quarter_date = ceiling_date(date, "quarter") - days(1),
    # Intra-quarter month sequence (Month 1, 2, or 3 of the quarter)
    month_in_qtr = paste0("m", ((month(date) - 1) %% 3) + 1)
  ) %>%
  select(quarter_date, month_in_qtr, activity_index) %>%
  pivot_wider(names_from = month_in_qtr, values_from = activity_index) %>%
  mutate(
    # Sequential information sets available to an analyst inside the quarter:
    info_m1 = m1,
    info_m2 = (m1 + m2) / 2,
    info_m3 = (m1 + m2 + m3) / 3
  )

# 3. Merge with Official Real GDP
df_midas_panel <- df_gdp %>%
  inner_join(df_intraquarter, by = c("date" = "quarter_date")) %>%
  mutate(d_covid = if_else(date == as.Date("2020-06-30"), 1, 0)) %>%
  filter(!is.na(gdp_growth_yoy))

# ------------------------------------------------------------------------------
# 4. ESTIMATE TRUE UNRESTRICTED U-MIDAS SPECIFICATIONS (NESTED)
# ------------------------------------------------------------------------------
# Model 1: End of Month 1 (Only m1 known)
mod_m1 <- lm(gdp_growth_yoy ~ m1 + d_covid, data = df_midas_panel)

# Model 2: End of Month 2 (m1 and m2 enter unrestricted)
mod_m2 <- lm(gdp_growth_yoy ~ m1 + m2 + d_covid, data = df_midas_panel)

# Model 3: End of Month 3 (m1, m2, and m3 all enter unrestricted)
mod_m3 <- lm(gdp_growth_yoy ~ m1 + m2 + m3 + d_covid, data = df_midas_panel)

# ------------------------------------------------------------------------------
# 5. COMPUTE PREDICTIONS (EXCLUDING ACUTE COVID SHOCK)
# ------------------------------------------------------------------------------
df_eval_midas <- df_midas_panel %>%
  filter(d_covid == 0) %>%
  mutate(
    pred_m1 = predict(mod_m1, newdata = .),
    pred_m2 = predict(mod_m2, newdata = .),
    pred_m3 = predict(mod_m3, newdata = .)
  )

# ------------------------------------------------------------------------------
# 6. SCORECARD & PRECISION CURVE
# ------------------------------------------------------------------------------
precision_curve_unrestricted <- tibble(
  Stage = c("Month 1 (Preliminary)", "Month 2 (Intermediate)", "Month 3 (Final)"),
  Month_Index = c(1, 2, 3),
  RMSE = c(
    sqrt(mean((df_eval_midas$gdp_growth_yoy - df_eval_midas$pred_m1)^2)),
    sqrt(mean((df_eval_midas$gdp_growth_yoy - df_eval_midas$pred_m2)^2)),
    sqrt(mean((df_eval_midas$gdp_growth_yoy - df_eval_midas$pred_m3)^2))
  ),
  MAE = c(
    mean(abs(df_eval_midas$gdp_growth_yoy - df_eval_midas$pred_m1)),
    mean(abs(df_eval_midas$gdp_growth_yoy - df_eval_midas$pred_m2)),
    mean(abs(df_eval_midas$gdp_growth_yoy - df_eval_midas$pred_m3))
  )
)

cat("=== True Unrestricted U-MIDAS Precision Scorecard ===\n")
print(precision_curve_unrestricted)

# Plot the unrestricted precision curve
p_unrestricted <- ggplot(precision_curve_unrestricted, aes(x = Month_Index, y = RMSE)) +
  geom_line(color = "#1f77b4", linewidth = 1.3) +
  geom_point(color = "#d95f02", size = 4) +
  geom_text(
    aes(label = paste0(round(RMSE, 2), "%")), 
    vjust = -1.2, 
    fontface = "bold", 
    size = 4.5
  ) +
  scale_x_continuous(
    breaks = c(1, 2, 3), 
    labels = c("Month 1\n(Preliminary)", "Month 2\n(Intermediate)", "Month 3\n(Final)")
  ) +
  scale_y_continuous(
    limits = c(0, max(precision_curve_unrestricted$RMSE) * 1.3),
    labels = function(x) paste0(x, "%")
  ) +
  theme_minimal(base_size = 13) +
  theme(
    plot.title = element_text(face = "bold", size = 15),
    panel.grid.minor = element_blank()
  ) +
  labs(
    title    = "Unrestricted U-MIDAS Nowcast Precision Curve",
    subtitle = "Optimal OLS lag weighting as intra-quarter monthly data arrives (2014-2026)",
    x        = "Information Set Inside Quarter",
    y        = "Forecast Error (RMSE in % points)"
  )

ggsave("output/plot_intraquarter_rmse.png", plot = p_unrestricted, width = 8, height = 5, dpi = 300)