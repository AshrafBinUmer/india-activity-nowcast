# ==============================================================================
# Script: 02_clean.R
# Purpose: Phase 2 - Co-Movement Diagnostics, Outlier Treatment (FRED-MD MAD),
#          and Stationarity Verification (ADF Testing).
# Inputs:  data/processed/df_master_monthly.rds
# Outputs: data/processed/df_master_clean.rds
# ==============================================================================

library(tidyverse)
library(tseries)

# ------------------------------------------------------------------------------
# 1. LOAD MASTER PANEL & ISOLATE FEATURES
# ------------------------------------------------------------------------------
df_master_monthly <- readRDS("data/processed/df_master_monthly.rds")

df_features_raw <- df_master_monthly %>% 
  select(-date)

# ------------------------------------------------------------------------------
# 2. PRE-TREATMENT DIAGNOSTICS (PEARSON VS. SPEARMAN)
# ------------------------------------------------------------------------------
# Pearson detects linear co-movement but is sensitive to tail leverage (COVID).
# Spearman ranks observations, revealing underlying monotonic correlation.
cor_pearson_raw  <- cor(df_features_raw, use = "complete.obs", method = "pearson")
cor_spearman_raw <- cor(df_features_raw, use = "complete.obs", method = "spearman")

cat("=== Raw Pearson Correlation Matrix (Pre-Treatment) ===\n")
print(round(cor_pearson_raw, 2))

cat("\n=== Spearman Rank Correlation Matrix (Pre-Treatment) ===\n")
print(round(cor_spearman_raw, 2))

# ------------------------------------------------------------------------------
# 3. OUTLIER TREATMENT: FRED-MD MAD WINSORIZATION
# ------------------------------------------------------------------------------
# Implement the McCracken & Ng (FRED-MD) institutional standard:
# Clamp values exceeding Median +/- 3.5 * MAD to preserve crisis direction
# while eliminating explosive covariance leverage (e.g., April 2021 base effects).

winsorize_mad <- function(x, k = 3.5) {
  med     <- median(x, na.rm = TRUE)
  mad_val <- mad(x, na.rm = TRUE) # Includes standard 1.4826 normal consistency scale
  
  lower_bound <- med - k * mad_val
  upper_bound <- med + k * mad_val
  
  pmin(pmax(x, lower_bound), upper_bound)
}

df_master_clean <- df_master_monthly %>%
  mutate(across(where(is.numeric), ~ winsorize_mad(.x, k = 3.5)))

# Post-treatment correlation verification
cor_pearson_clean <- cor(df_master_clean %>% select(-date), use = "complete.obs")

cat("\n=== Cleaned Pearson Correlation Matrix (Post-MAD Winsorization) ===\n")
print(round(cor_pearson_clean, 2))

# ------------------------------------------------------------------------------
# 4. STATIONARITY VERIFICATION: AUGMENTED DICKEY-FULLER (ADF) TEST
# ------------------------------------------------------------------------------
# Test H0: Series contains a unit root (non-stationary).
# Rejecting H0 (p < 0.05) confirms mean-reversion around trend.
adf_results <- df_master_clean %>%
  select(-date) %>%
  purrr::imap_dfr(~ {
    test <- tseries::adf.test(.x, alternative = "stationary")
    tibble(
      indicator     = .y,
      adf_stat      = round(test$statistic, 3),
      p_value       = round(test$p.value, 4),
      is_stationary = test$p.value < 0.05
    )
  })

cat("\n=== Augmented Dickey-Fuller (ADF) Scorecard ===\n")
print(adf_results)

# ------------------------------------------------------------------------------
# 5. EXPORT CLEANED PANEL
# ------------------------------------------------------------------------------
saveRDS(df_master_clean, file = "data/processed/df_master_clean.rds")
write.csv(df_master_clean, file = "data/processed/df_master_clean.csv", row.names = FALSE)

cat("\nCleaned master panel successfully saved to 'data/processed/df_master_clean.rds'.\n")