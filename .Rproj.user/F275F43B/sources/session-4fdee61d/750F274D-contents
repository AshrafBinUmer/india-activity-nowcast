# ==============================================================================
# Script: 03_pca_index.R
# Purpose: Phase 3 - Dimensionality Reduction (PCA Factor Extraction),
#          Sign Alignment, and Validation against Quarterly Real GDP.
# Inputs:  data/processed/df_master_clean.rds
#          data/processed/gdp_quarterly_clean.rds
# Outputs: data/processed/df_activity_index.rds
#          output/plot_monthly_activity_index.png
#          output/plot_quarterly_gdp_vs_activity.png
# ==============================================================================

library(tidyverse)
library(lubridate)
library(zoo)

# ------------------------------------------------------------------------------
# 1. LOAD CLEANED MONTHLY PANEL & RUN PCA
# ------------------------------------------------------------------------------
df_master_clean <- readRDS("data/processed/df_master_clean.rds")

# Isolate numeric features
features_clean <- df_master_clean %>%
  select(
    iip_gen_yoy,
    iip_elec_yoy,
    diesel_yoy,
    petrol_yoy,
    consumer_nondurables_yoy,
    exports_yoy,
    imports_yoy,
    credit_growth_yoy
  )

# PCA with standardization (mean = 0, sd = 1)
pca_model <- prcomp(features_clean, center = TRUE, scale. = TRUE)

# Variance explained summary
pca_summary <- summary(pca_model)
cat("=== Proportion of Variance Explained by Each PC ===\n")
print(round(pca_summary$importance[, 1:4], 3))

# ------------------------------------------------------------------------------
# 2. SIGN ALIGNMENT & ACTIVITY INDEX CONSTRUCTION
# ------------------------------------------------------------------------------
# In linear algebra, eigenvector signs are arbitrary.
# Align sign to IIP General so positive = economic expansion.
sign_flip <- if (pca_model$rotation["iip_gen_yoy", 1] < 0) -1 else 1

loadings_clean <- pca_model$rotation[, 1] * sign_flip
pc1_scores     <- pca_model$x[, 1] * sign_flip

cat("\n=== Aligned Factor Loadings for PC1 ===\n")
print(round(loadings_clean, 3))

# Construct monthly activity index dataframe
df_activity_index <- tibble(
  date           = df_master_clean$date,
  activity_index = pc1_scores
) %>%
  mutate(
    # 3-Month Moving Average to smooth out short-run calendar noise
    activity_3mma = rollmean(activity_index, k = 3, fill = NA, align = "right")
  )

# Save processed index artifact
saveRDS(df_activity_index, file = "data/processed/df_activity_index.rds")
write.csv(df_activity_index, file = "data/processed/df_activity_index.csv", row.names = FALSE)
cat("\nSaved monthly Activity Index to 'data/processed/df_activity_index.rds'.\n")

# ------------------------------------------------------------------------------
# 3. VALIDATION: AGGREGATE TO QUARTERLY & MERGE WITH MoSPI REAL GDP
# ------------------------------------------------------------------------------
gdp_clean <- readRDS("data/processed/gdp_quarterly_clean.rds")

# Aggregate monthly index to calendar quarter-ends (mean of 3 months)
df_quarterly_activity <- df_activity_index %>%
  mutate(quarter_date = ceiling_date(date, "quarter") - days(1)) %>%
  group_by(quarter_date) %>%
  summarise(
    activity_qtr = mean(activity_index), 
    .groups = "drop"
  )

# Merge with official GDP
df_validation <- gdp_clean %>%
  inner_join(df_quarterly_activity, by = c("date" = "quarter_date"))

# Compute correlation
val_corr <- cor(df_validation$gdp_growth_yoy, df_validation$activity_qtr)
cat("\n=== Validation Correlation: Quarterly Real GDP vs. Activity Index ===\n")
cat("Pearson Correlation (r):", round(val_corr, 4), "\n")
cat("Variance Accounted For (r^2):", round(val_corr^2, 4) * 100, "%\n")

# ------------------------------------------------------------------------------
# 4. VISUALIZATION & EXPORT
# ------------------------------------------------------------------------------

# Plot A: Monthly Activity Index (Raw vs. 3MMA)
p_monthly <- ggplot(df_activity_index, aes(x = date)) +
  geom_hline(yintercept = 0, linetype = "dashed", color = "gray50") +
  geom_line(aes(y = activity_index), color = "gray75", linewidth = 0.6) +
  geom_line(aes(y = activity_3mma), color = "#1f77b4", linewidth = 1.1) +
  theme_minimal(base_size = 13) +
  labs(
    title = "High-Frequency Indian Economic Activity Index (Monthly PC1)",
    subtitle = "Gray = Raw Monthly PC1 | Blue = 3-Month Moving Average (Quarterly Trend)",
    x = "Year",
    y = "Activity Level (0 = Historical Trend)"
  )

# Plot B: Quarterly Tracking (Standardized Z-Scores vs. Official GDP)
p_quarterly <- df_validation %>%
  mutate(
    gdp_scaled      = as.numeric(scale(gdp_growth_yoy)),
    activity_scaled = as.numeric(scale(activity_qtr))
  ) %>%
  ggplot(aes(x = date)) +
  geom_hline(yintercept = 0, linetype = "dashed", color = "gray60") +
  geom_line(aes(y = gdp_scaled, color = "Official Real GDP YoY (MoSPI)"), linewidth = 1.1) +
  geom_line(aes(y = activity_scaled, color = "Activity Index (Our PC1)"), linewidth = 1.1, linetype = "twodash") +
  scale_color_manual(values = c(
    "Official Real GDP YoY (MoSPI)" = "#d95f02", 
    "Activity Index (Our PC1)"      = "#1f77b4"
  )) +
  theme_minimal(base_size = 13) +
  theme(legend.position = "top") +
  labs(
    title = "Official Real GDP vs. Our Activity Index (Quarterly)",
    subtitle = paste0("Standardized Z-Scores | 2014-2026 | Correlation r = ", round(val_corr, 3)),
    x = "Year",
    y = "Standardized Units",
    color = ""
  )

# Save plots to output/
ggsave("output/plot_monthly_activity_index.png", plot = p_monthly, width = 9, height = 5, dpi = 300)
ggsave("output/plot_quarterly_gdp_vs_activity.png", plot = p_quarterly, width = 9, height = 5, dpi = 300)

cat("\nPlots successfully saved to 'output/'.\n")