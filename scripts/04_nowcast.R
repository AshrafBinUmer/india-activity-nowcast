# ==============================================================================
# Script: 04_nowcast_bridge.R
# Purpose: Phase 4 - Bridge Equation Estimation (OLS), Newey-West (HAC) SEs,
#          Residual Autocorrelation Diagnostics, Sub-Sample Transparency,
#          and Capstone Visualization.
# Inputs:  data/processed/gdp_quarterly_clean.rds
#          data/processed/df_activity_index.rds
# Outputs: data/processed/bridge_model.rds
#          data/processed/df_nowcast_final.rds
#          output/gdp_nowcast_actual_vs_fitted.png
# ==============================================================================

library(tidyverse)
library(lubridate)
library(sandwich)
library(lmtest)

# ------------------------------------------------------------------------------
# 1. LOAD DATA & AGGREGATE ACTIVITY INDEX TO QUARTERLY
# ------------------------------------------------------------------------------
gdp_clean         <- readRDS("data/processed/gdp_quarterly_clean.rds")
df_activity_index <- readRDS("data/processed/df_activity_index.rds")

# Aggregate monthly index to calendar quarter-ends (3-month arithmetic mean)
df_quarterly_activity <- df_activity_index %>%
  mutate(quarter_date = ceiling_date(date, "quarter") - days(1)) %>%
  group_by(quarter_date) %>%
  summarise(
    activity_qtr = mean(activity_index),
    .groups      = "drop"
  )

# Merge with official MoSPI quarterly Real GDP
df_bridge_data <- gdp_clean %>%
  inner_join(df_quarterly_activity, by = c("date" = "quarter_date")) %>%
  mutate(
    # Acute COVID lockdown control: Q1 FY20-21 (Quarter ending June 30, 2020)
    d_covid = if_else(date == as.Date("2020-06-30"), 1, 0)
  )

# ------------------------------------------------------------------------------
# 2. ESTIMATE THE BRIDGE EQUATION (OLS)
# ------------------------------------------------------------------------------
# Specification: Real GDP YoY = beta_0 + beta_1 * Activity_Qtr + beta_2 * D_COVID + e
bridge_model <- lm(gdp_growth_yoy ~ activity_qtr + d_covid, data = df_bridge_data)

cat("=== Standard OLS Regression Summary ===\n")
print(summary(bridge_model))

# ------------------------------------------------------------------------------
# 3. SERIAL CORRELATION & NEWEY-WEST (HAC) ROBUST STANDARD ERRORS
# ------------------------------------------------------------------------------
# A. Durbin-Watson test for 1st-order serial correlation
dw_test <- lmtest::dwtest(bridge_model)
cat("\n=== Durbin-Watson Autocorrelation Test ===\n")
print(dw_test)

# B. Breusch-Godfrey test up to lag 4 (accounts for 4-quarter YoY overlap)
bg_test <- lmtest::bgtest(bridge_model, order = 4)
cat("\n=== Breusch-Godfrey Serial Correlation Test (Lags 1-4) ===\n")
print(bg_test)

# C. Newey-West (HAC) covariance matrix with lag truncation = 4
hac_vcov <- sandwich::NeweyWest(bridge_model, lag = 4, prewhite = FALSE)
cat("\n=== Bridge Model: Newey-West (HAC) Robust Coefficients ===\n")
print(lmtest::coeftest(bridge_model, vcov = hac_vcov))

# ------------------------------------------------------------------------------
# 4. COMPUTE IN-SAMPLE NOWCAST PREDICTIONS & OVERALL ERROR METRICS
# ------------------------------------------------------------------------------
df_bridge_data <- df_bridge_data %>%
  mutate(gdp_nowcast = predict(bridge_model, newdata = .))

error_metrics_overall <- df_bridge_data %>%
  filter(d_covid == 0) %>%
  summarise(
    rmse = sqrt(mean((gdp_growth_yoy - gdp_nowcast)^2)),
    mae  = mean(abs(gdp_growth_yoy - gdp_nowcast))
  )

cat("\n=== Full Sample Error Scorecard (Excluding Q1 FY21) ===\n")
cat("Root Mean Squared Error (RMSE):", round(error_metrics_overall$rmse, 2), "pp\n")
cat("Mean Absolute Error (MAE):     ", round(error_metrics_overall$mae, 2), "pp\n")

# ------------------------------------------------------------------------------
# 5. SUB-SAMPLE PERFORMANCE EVALUATION (POINT 4 TRANSPARENCY)
# ------------------------------------------------------------------------------
pre_covid_eval <- df_bridge_data %>%
  filter(date < as.Date("2020-03-01")) %>%
  summarise(
    sub_sample = "Pre-COVID (2014-2019)",
    n_quarters = n(),
    r_squared  = cor(gdp_growth_yoy, gdp_nowcast)^2,
    rmse       = sqrt(mean((gdp_growth_yoy - gdp_nowcast)^2)),
    mae        = mean(abs(gdp_growth_yoy - gdp_nowcast))
  )

post_covid_eval <- df_bridge_data %>%
  filter(date >= as.Date("2022-01-01")) %>%
  summarise(
    sub_sample = "Post-COVID (2022-2026)",
    n_quarters = n(),
    r_squared  = cor(gdp_growth_yoy, gdp_nowcast)^2,
    rmse       = sqrt(mean((gdp_growth_yoy - gdp_nowcast)^2)),
    mae        = mean(abs(gdp_growth_yoy - gdp_nowcast))
  )

sub_sample_table <- bind_rows(pre_covid_eval, post_covid_eval)
cat("\n=== Sub-Sample Performance (Completely Free of COVID Dummy Leverage) ===\n")
print(sub_sample_table)

# ------------------------------------------------------------------------------
# 6. CAPSTONE VISUALIZATION: ACTUAL VS. NOWCAST GDP
# ------------------------------------------------------------------------------
p_nowcast <- ggplot(df_bridge_data, aes(x = date)) +
  geom_hline(yintercept = 0, linetype = "dashed", color = "gray60") +
  geom_line(
    aes(y = gdp_growth_yoy, color = "Official Real GDP Growth (MoSPI)"), 
    linewidth = 1.1
  ) +
  geom_line(
    aes(y = gdp_nowcast, color = "Bridge Model Nowcast"), 
    linewidth = 1.1, 
    linetype  = "twodash"
  ) +
  geom_point(
    aes(y = gdp_growth_yoy, color = "Official Real GDP Growth (MoSPI)"), 
    size = 1.8
  ) +
  scale_color_manual(values = c(
    "Official Real GDP Growth (MoSPI)" = "#d95f02",
    "Bridge Model Nowcast"             = "#1f77b4"
  )) +
  scale_y_continuous(labels = function(x) paste0(x, "%")) +
  theme_minimal(base_size = 13) +
  theme(
    legend.position  = "top",
    plot.title       = element_text(face = "bold", size = 15),
    plot.subtitle    = element_text(color = "gray30"),
    panel.grid.minor = element_blank()
  ) +
  labs(
    title    = "High-Frequency Indian Real GDP Nowcasting Model",
    subtitle = "Official MoSPI Real GDP YoY Growth vs. Bridge Equation Nowcast (2014-2026)",
    x        = "Quarter Ending",
    y        = "YoY Growth Rate (%)",
    color    = ""
  )

# Save high-resolution capstone plot
ggsave(
  filename = "output/gdp_nowcast_actual_vs_fitted.png", 
  plot     = p_nowcast, 
  width    = 10, 
  height   = 5.5, 
  dpi      = 300
)

# ------------------------------------------------------------------------------
# 7. SAVE ARTIFACTS
# ------------------------------------------------------------------------------
saveRDS(bridge_model, file = "data/processed/bridge_model.rds")
saveRDS(df_bridge_data, file = "data/processed/df_nowcast_final.rds")
write.csv(df_bridge_data, file = "data/processed/df_nowcast_final.csv", row.names = FALSE)

cat("\nBridge model and final dataset saved to 'data/processed/'.\n")
cat("Capstone figure saved to 'output/gdp_nowcast_actual_vs_fitted.png'.\n")

# 1. Print the Newey-West HAC Robust Coefficients and DW test
print(lmtest::coeftest(bridge_model, vcov = hac_vcov))
print(dw_test)

# 2. Print the Sub-Sample Scorecard (Pre-COVID vs. Post-COVID)
print(sub_sample_table)