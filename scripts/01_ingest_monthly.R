# ==============================================================================
# Script: 01_ingest_monthly.R
# Purpose: Ingest & standardize 8 monthly indicators across 4 pillars,
#          then construct the balanced 144-month analytical master panel.
# Target: data/processed/df_master_monthly.rds
# ==============================================================================

library(readr)
library(readxl)
library(dplyr)
library(tidyr)
library(stringr)
library(lubridate)
library(purrr)

# ------------------------------------------------------------------------------
# 1. PILLAR 1: Industrial Activity (IIP General & Electricity)
# ------------------------------------------------------------------------------
df_iip <- read_csv("data/raw/raw_iip_monthly.csv", show_col_types = FALSE) %>%
  select(
    date      = time_period,
    indicator = inds_prod_class_rn,
    value     = obs_value
  ) %>%
  filter(indicator %in% c("SEC_GEN_INDX", "SEC_ELECTY")) %>%
  pivot_wider(names_from = indicator, values_from = value) %>%
  rename(
    iip_general = SEC_GEN_INDX,
    iip_elec    = SEC_ELECTY
  ) %>%
  arrange(date) %>%
  mutate(
    iip_gen_yoy  = (iip_general / lag(iip_general, 12) - 1) * 100,
    iip_elec_yoy = (iip_elec / lag(iip_elec, 12) - 1) * 100
  ) %>%
  select(date, iip_gen_yoy, iip_elec_yoy)

# ------------------------------------------------------------------------------
# 2. PILLAR 1 & 2: Fuel Consumption (High-Speed Diesel & Petrol Motor Spirit)
# ------------------------------------------------------------------------------
all_sheets    <- excel_sheets("data/raw/raw_ppac_fuel.xls")
fy_sheets     <- grep("^[0-9]{4}-[0-9]{2}$", all_sheets, value = TRUE)
target_sheets <- fy_sheets[fy_sheets >= "2013-14"]

parse_ppac_sheet <- function(sheet_name) {
  raw <- read_excel("data/raw/raw_ppac_fuel.xls", sheet = sheet_name, col_names = FALSE)
  
  header_row_idx <- which(apply(raw, 1, function(r) any(str_trim(r) == "APR", na.rm = TRUE)))[1]
  month_names    <- toupper(str_trim(unlist(raw[header_row_idx, 2:13], use.names = FALSE)))
  
  hsd_row_idx <- which(str_trim(raw[[1]]) == "HSD")[1]
  ms_row_idx  <- which(str_trim(raw[[1]]) == "MS")[1]
  
  hsd_vals <- as.numeric(unlist(raw[hsd_row_idx, 2:13], use.names = FALSE))
  ms_vals  <- as.numeric(unlist(raw[ms_row_idx, 2:13], use.names = FALSE))
  
  start_year <- as.numeric(substr(sheet_name, 1, 4))
  
  tibble(
    month_abbr = month_names,
    diesel_hsd = hsd_vals,
    petrol_ms  = ms_vals
  ) %>%
    filter(month_abbr %in% c("APR","MAY","JUN","JUL","AUG","SEP","OCT","NOV","DEC","JAN","FEB","MAR")) %>%
    mutate(
      month_num = match(month_abbr, c("JAN","FEB","MAR","APR","MAY","JUN","JUL","AUG","SEP","OCT","NOV","DEC")),
      cal_year  = if_else(month_abbr %in% c("JAN","FEB","MAR"), start_year + 1, start_year),
      date      = ceiling_date(make_date(cal_year, month_num, 1), "month") - days(1)
    ) %>%
    select(date, diesel_hsd, petrol_ms)
}

df_fuel <- map_dfr(target_sheets, parse_ppac_sheet) %>%
  arrange(date) %>%
  filter(!is.na(diesel_hsd)) %>%
  distinct(date, .keep_all = TRUE) %>%
  mutate(
    diesel_yoy = (diesel_hsd / lag(diesel_hsd, 12) - 1) * 100,
    petrol_yoy = (petrol_ms / lag(petrol_ms, 12) - 1) * 100
  ) %>%
  select(date, diesel_yoy, petrol_yoy)

# ------------------------------------------------------------------------------
# 3. PILLAR 3: External Trade (Merchandise Exports & Imports)
# ------------------------------------------------------------------------------
df_trade <- read_csv("data/raw/raw_trade_monthly.csv", show_col_types = FALSE) %>%
  select(fy_raw = c1, month_raw = c2, exports_raw = c3, imports_raw = c4) %>%
  fill(fy_raw, .direction = "down") %>%
  filter(month_raw %in% month.name) %>%
  mutate(
    start_year  = as.numeric(substr(fy_raw, 1, 4)),
    month_num   = match(month_raw, month.name),
    cal_year    = if_else(month_num %in% 1:3, start_year + 1, start_year),
    date        = ceiling_date(make_date(cal_year, month_num, 1), "month") - days(1),
    exports_usd = parse_number(exports_raw),
    imports_usd = parse_number(imports_raw)
  ) %>%
  select(date, exports_usd, imports_usd) %>%
  arrange(date) %>%
  distinct(date, .keep_all = TRUE) %>%
  mutate(
    exports_yoy = (exports_usd / lag(exports_usd, 12) - 1) * 100,
    imports_yoy = (imports_usd / lag(imports_usd, 12) - 1) * 100
  ) %>%
  select(date, exports_yoy, imports_yoy)

# ------------------------------------------------------------------------------
# 4. PILLAR 4: Financial Intermediation (RBI Non-Food Bank Credit Splicing)
# ------------------------------------------------------------------------------
# A. Parse Old Format (2007 - 2018)
credit_old_raw <- read_csv("data/raw/raw_credit_old.csv", show_col_types = FALSE)
val_cols_old   <- which(names(credit_old_raw) == "c3"):ncol(credit_old_raw)

df_credit_old <- tibble(
  date_raw            = unlist(credit_old_raw[7, val_cols_old], use.names = FALSE),
  non_food_credit_raw = unlist(credit_old_raw[10, val_cols_old], use.names = FALSE)
) %>%
  filter(!is.na(date_raw), !is.na(non_food_credit_raw)) %>%
  mutate(
    date            = ceiling_date(dmy(date_raw), "month") - days(1),
    non_food_credit = parse_number(non_food_credit_raw)
  ) %>%
  select(date, non_food_credit) %>%
  filter(date < as.Date("2019-01-01"))

# B. Parse New Format (2019 to Present)
credit_new_raw <- read_csv("data/raw/raw_credit_new.csv", show_col_types = FALSE)
val_cols_new   <- which(names(credit_new_raw) == "c3"):ncol(credit_new_raw)

df_credit_new <- tibble(
  date_raw            = unlist(credit_new_raw[7, val_cols_new], use.names = FALSE),
  non_food_credit_raw = unlist(credit_new_raw[11, val_cols_new], use.names = FALSE)
) %>%
  filter(!is.na(date_raw), !is.na(non_food_credit_raw)) %>%
  mutate(
    date            = ceiling_date(dmy(date_raw), "month") - days(1),
    non_food_credit = parse_number(non_food_credit_raw)
  ) %>%
  select(date, non_food_credit)

# C. Splice and compute YoY growth
df_credit <- bind_rows(df_credit_old, df_credit_new) %>%
  arrange(date) %>%
  distinct(date, .keep_all = TRUE) %>%
  mutate(
    credit_growth_yoy = (non_food_credit / lag(non_food_credit, 12) - 1) * 100
  ) %>%
  select(date, credit_growth_yoy)

# ------------------------------------------------------------------------------
# 5. PILLAR 2: Consumption Essentials (IIP Consumer Non-Durables)
# ------------------------------------------------------------------------------
iip_use_raw  <- read_csv("data/raw/raw_iip_use_based.csv", show_col_types = FALSE)
val_cols_use <- which(names(iip_use_raw) == "c2"):ncol(iip_use_raw)

df_nondurables <- tibble(
  date_str = unlist(iip_use_raw[6, val_cols_use], use.names = FALSE),
  raw_val  = unlist(iip_use_raw[12, val_cols_use], use.names = FALSE)
) %>%
  filter(!is.na(date_str), grepl("^[0-9]{4}:[0-9]{2}", date_str)) %>%
  mutate(
    cal_year             = as.numeric(substr(date_str, 1, 4)),
    month_num            = as.numeric(substr(date_str, 6, 7)),
    date                 = ceiling_date(make_date(cal_year, month_num, 1), "month") - days(1),
    consumer_nondurables = parse_number(raw_val)
  ) %>%
  select(date, consumer_nondurables) %>%
  arrange(date) %>%
  distinct(date, .keep_all = TRUE) %>%
  mutate(
    consumer_nondurables_yoy = (consumer_nondurables / lag(consumer_nondurables, 12) - 1) * 100
  ) %>%
  select(date, consumer_nondurables_yoy)

# ------------------------------------------------------------------------------
# 6. UNIFIED MASTER PANEL CONSTRUCTION
# ------------------------------------------------------------------------------
df_master_monthly <- df_iip %>%
  inner_join(df_fuel, by = "date") %>%
  inner_join(df_trade, by = "date") %>%
  inner_join(df_credit, by = "date") %>%
  inner_join(df_nondurables, by = "date") %>%
  arrange(date) %>%
  filter(date >= as.Date("2014-04-01"))

# ------------------------------------------------------------------------------
# 7. SAVE PROCESSED ARTIFACTS
# ------------------------------------------------------------------------------
saveRDS(df_master_monthly, file = "data/processed/df_master_monthly.rds")
write.csv(df_master_monthly, file = "data/processed/df_master_monthly.csv", row.names = FALSE)

cat("Successfully constructed and saved 'data/processed/df_master_monthly.rds'!\n")
cat("Dimensions:", nrow(df_master_monthly), "months x", ncol(df_master_monthly), "columns.\n")