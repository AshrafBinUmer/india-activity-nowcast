# ==============================================================================
# Script: 06_oos_backtest.R
# Purpose: Strict Expanding-Window Out-of-Sample (OOS) Backtest,
#          AR(1) Naive Benchmark Comparison, and Diebold-Mariano Test.
# Inputs:  data/processed/df_master_monthly.rds
#          data/processed/gdp_quarterly_clean.rds
# Outputs: output/plot_oos_backtest.png
# ==============================================================================

library(tidyverse)
library(lubridate)
library(forecast) # for dm.test

# 1. Load Data
df_monthly_raw <- readRDS("data/processed/df_master_monthly.rds")
df_gdp_raw     <- readRDS("data/processed/gdp_quarterly_clean.rds")

# Target quarters vector (starting from 2014Q2 onwards)
target_quarters <- df_gdp_raw %>% 
  filter(!is.na(gdp_growth_yoy)) %>% 
  arrange(date)

# Define burn-in window: Initial training ends 2018Q4 (Quarter ending 2018-12-31)
burn_in_date <- as.Date("2018-12-31")
eval_quarters <- target_quarters %>% filter(date > burn_in_date)

cat("Total evaluation quarters for OOS backtest:", nrow(eval_quarters), "\n")
cat("OOS Horizon:", as.character(min(eval_quarters$date)), "to", as.character(max(eval_quarters$date)), "\n")

# Helper function: MAD Winsorization
winsorize_mad_vec <- function(x, k = 3.5) {
  med <- median(x, na.rm = TRUE)
  m_val <- mad(x, na.rm = TRUE)
  pmin(pmax(x, med - k * m_val), med + k * m_val)
}

# ------------------------------------------------------------------------------
# 2. RECURSIVE EXPANDING-WINDOW LOOP
# ------------------------------------------------------------------------------
oos_records <- vector("list", nrow(eval_quarters))

for (i in seq_len(nrow(eval_quarters))) {
  q_target_date <- eval_quarters$date[i]
  
  # A. Historical slices available AT TIME t (strictly before q_target_date)
  # GDP known up to previous quarter:
  hist_gdp <- target_quarters %>% filter(date < q_target_date)
  
  # Monthly data available up to target quarter-end
  hist_monthly <- df_monthly_raw %>% filter(date <= q_target_date)
  
  # B. STEP 1: In-sample MAD Winsorization (NO look-ahead)
  hist_clean <- hist_monthly %>%
    mutate(across(where(is.numeric), ~ winsorize_mad_vec(.x, k = 3.5)))
  
  # C. STEP 2: In-sample PCA Factor Extraction
  feats <- hist_clean %>% select(-date)
  pca_step <- prcomp(feats, center = TRUE, scale. = TRUE)
  
  # Sign alignment based on IIP General
  s_flip <- if (pca_step$rotation["iip_gen_yoy", 1] < 0) -1 else 1
  pc1_step <- pca_step$x[, 1] * s_flip
  
  # Monthly activity index up to target date
  df_act_step <- tibble(
    date           = hist_clean$date,
    activity_index = pc1_step
  ) %>%
    mutate(quarter_date = ceiling_date(date, "quarter") - days(1)) %>%
    group_by(quarter_date) %>%
    summarise(activity_qtr = mean(activity_index), .groups = "drop")
  
  # D. STEP 3: Fit Bridge Equation strictly on historical quarters
  train_data <- hist_gdp %>%
    inner_join(df_act_step, by = c("date" = "quarter_date")) %>%
    mutate(d_covid = if_else(date == as.Date("2020-06-30"), 1, 0))
  
  # Bridge Model
  fit_bridge <- lm(gdp_growth_yoy ~ activity_qtr + d_covid, data = train_data)
  
  # AR(1) Benchmark Model
  fit_ar1 <- lm(gdp_growth_yoy ~ lag(gdp_growth_yoy, 1), data = train_data)
  
  # E. STEP 4: Out-of-Sample Forecast for Quarter t+1
  target_act_qtr <- df_act_step %>% filter(quarter_date == q_target_date) %>% pull(activity_qtr)
  is_covid_target <- if_else(q_target_date == as.Date("2020-06-30"), 1, 0)
  
  # Bridge OOS forecast
  pred_bridge <- predict(
    fit_bridge, 
    newdata = tibble(activity_qtr = target_act_qtr, d_covid = is_covid_target)
  )
  
  # AR(1) OOS forecast (using the most recent known GDP observation)
  last_known_gdp <- tail(train_data$gdp_growth_yoy, 1)
  pred_ar1 <- coef(fit_ar1)[1] + coef(fit_ar1)[2] * last_known_gdp
  
  # Actual realized GDP
  actual_gdp <- eval_quarters$gdp_growth_yoy[i]
  
  oos_records[[i]] <- tibble(
    date            = q_target_date,
    actual_gdp      = actual_gdp,
    pred_bridge_oos = as.numeric(pred_bridge),
    pred_ar1_oos    = as.numeric(pred_ar1),
    err_bridge      = actual_gdp - as.numeric(pred_bridge),
    err_ar1         = actual_gdp - as.numeric(pred_ar1)
  )
}

df_oos_results <- bind_rows(oos_records)

# ------------------------------------------------------------------------------
# 3. STATISTICAL EVALUATION & DIEBOLD-MARIANO TEST
# ------------------------------------------------------------------------------
# Evaluate excluding the structural shock quarter for clean OOS comparison
eval_clean <- df_oos_results %>% 
  filter(date != as.Date("2020-06-30"))

scorecard_oos <- tibble(
  Model = c("High-Frequency Bridge Nowcast (OOS)", "Naive AR(1) GDP Benchmark"),
  RMSE  = c(
    sqrt(mean(eval_clean$err_bridge^2)),
    sqrt(mean(eval_clean$err_ar1^2))
  ),
  MAE   = c(
    mean(abs(eval_clean$err_bridge)),
    mean(abs(eval_clean$err_ar1))
  )
)

cat("\n=== Out-of-Sample (OOS) Performance Scorecard (2019-2026) ===\n")
print(scorecard_oos)

# Diebold-Mariano Test for Statistically Significant Outperformance
dm_check <- forecast::dm.test(
  e1          = eval_clean$err_bridge, 
  e2          = eval_clean$err_ar1, 
  alternative = "less", # Test if Bridge errors are strictly smaller than AR(1)
  h           = 1
)

cat("\n=== Diebold-Mariano Test for Predictive Superiority ===\n")
print(dm_check)

# ------------------------------------------------------------------------------
# 4. PLOT OUT-OF-SAMPLE FORECASTS VS. ACTUAL GDP
# ------------------------------------------------------------------------------
p_oos <- ggplot(df_oos_results, aes(x = date)) +
  geom_hline(yintercept = 0, linetype = "dashed", color = "gray60") +
  geom_line(aes(y = actual_gdp, color = "Actual Real GDP Growth"), linewidth = 1.1) +
  geom_line(aes(y = pred_bridge_oos, color = "OOS Bridge Nowcast"), linewidth = 1.1, linetype = "twodash") +
  geom_line(aes(y = pred_ar1_oos, color = "Naive AR(1) Benchmark"), linewidth = 0.9, linetype = "dotted") +
  geom_point(aes(y = actual_gdp, color = "Actual Real GDP Growth"), size = 1.8) +
  scale_color_manual(values = c(
    "Actual Real GDP Growth"       = "#d95f02",
    "OOS Bridge Nowcast"           = "#1f77b4",
    "Naive AR(1) Benchmark"        = "#7570b3"
  )) +
  scale_y_continuous(labels = function(x) paste0(x, "%")) +
  theme_minimal(base_size = 13) +
  theme(legend.position = "top") +
  labs(
    title    = "Strict Out-of-Sample (OOS) Expanding-Window Backtest",
    subtitle = "Zero Look-Ahead: Recursive MAD, PCA, and OLS re-estimated at each step (2019-2026)",
    x        = "Quarter Ending",
    y        = "YoY Growth Rate (%)",
    color    = ""
  )

ggsave("output/plot_oos_backtest.png", plot = p_oos, width = 10, height = 5.5, dpi = 300)
cat("\nSaved OOS comparison plot to 'output/plot_oos_backtest.png'.\n")

print(scorecard_oos)
print(dm_check)
