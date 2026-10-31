# ==============================================================================
# Script: 05_live_nowcast.R
# Real-Time Operational Function for Nowcasting Real GDP YoY Growth
# ==============================================================================

library(tidyverse)

# 1. Load Pre-Trained Bridge Model and Index Data
bridge_model      <- readRDS("data/processed/bridge_model.rds")
df_activity_index <- readRDS("data/processed/df_activity_index.rds")

# 2. Define the Real-Time Nowcasting Function
nowcast_gdp <- function(activity_scores) {
  # Mean of available months in the target quarter
  avg_activity <- mean(activity_scores, na.rm = TRUE)
  
  # Predict using fitted coefficients: beta_0 + beta_1 * Activity (d_covid = 0)
  pred <- predict(
    bridge_model, 
    newdata = tibble(activity_qtr = avg_activity, d_covid = 0),
    interval = "confidence",
    level = 0.90
  )
  
  tibble(
    nowcast_gdp_yoy = round(pred[1, "fit"], 2),
    lower_90_ci     = round(pred[1, "lwr"], 2),
    upper_90_ci     = round(pred[1, "upr"], 2)
  )
}

# 3. Example: Run Nowcast on the Most Recent 3 Months in the Panel
recent_quarter_scores <- tail(df_activity_index$activity_index, 3)
latest_nowcast <- nowcast_gdp(recent_quarter_scores)

cat("=== Real-Time High-Frequency Real GDP Nowcast ===\n")
print(latest_nowcast)