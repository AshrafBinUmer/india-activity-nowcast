library(readxl)
sheets <- excel_sheets("data/raw/raw_gdp_constant.xlsx")
print(sheets)

# Inspect the top 6 rows of the 2011-12 base sheet
preview_11 <- read_excel("data/raw/raw_gdp_constant.xlsx", sheet = grep("2011", sheets, value = TRUE)[1], n_max = 6)
print(preview_11)

# Read first 8 rows without guessing column names
raw_rows <- read_excel("data/raw/raw_gdp_constant.xlsx", sheet = 1, col_names = FALSE, n_max = 8)

# Print as a standard data frame so RStudio shows all columns
as.data.frame(raw_rows)


library(readxl)
library(dplyr)
library(tidyr)
library(stringr)

# Define clean standard column names for the 11 columns
gdp_col_names <- c(
  "fy_year", "quarter", "pfce", "gfce", "gfcf", 
  "change_stock", "valuables", "exports", "imports", 
  "discrepancies", "real_gdp"
)

# Ingest Sheet 1 (Base: 2011-12)
df_gdp_2011 <- read_excel(
  path = "data/raw/raw_gdp_constant.xlsx", 
  sheet = 1, 
  skip = 6,                  # Skips titles and index numbers
  col_names = gdp_col_names
) %>%
  # Fix merged fiscal year cells
  fill(fy_year, .direction = "down") %>%
  # Remove trailing footnote rows or blanks by keeping only valid quarters (Q1 to Q4)
  filter(quarter %in% c("Q1", "Q2", "Q3", "Q4")) %>%
  # Ensure all numerical series are strictly numeric
  mutate(across(pfce:real_gdp, as.numeric)) %>%
  # Label the base series
  mutate(base_series = "2011-12")

# Quick verification
head(df_gdp_2011, 4)
tail(df_gdp_2011, 4)

library(lubridate)

df_gdp_clean <- df_gdp_2011 %>%
  # Extract the starting calendar year (e.g., "2011-12" -> 2011)
  mutate(start_year = as.numeric(substr(fy_year, 1, 4))) %>%
  # Construct standardized calendar quarter end dates
  mutate(
    date = case_when(
      quarter == "Q1" ~ as.Date(paste0(start_year, "-06-30")),
      quarter == "Q2" ~ as.Date(paste0(start_year, "-09-30")),
      quarter == "Q3" ~ as.Date(paste0(start_year, "-12-31")),
      quarter == "Q4" ~ as.Date(paste0(start_year + 1, "-03-31"))
    )
  ) %>%
  arrange(date) %>%
  # Calculate Year-on-Year (YoY) growth rate (4 quarters lag)
  mutate(
    gdp_growth_yoy = (real_gdp / lag(real_gdp, 4) - 1) * 100,
    pfce_growth_yoy = (pfce / lag(pfce, 4) - 1) * 100,
    gfcf_growth_yoy = (gfcf / lag(gfcf, 4) - 1) * 100
  ) %>%
  select(date, fy_year, quarter, real_gdp, gdp_growth_yoy, pfce_growth_yoy, gfcf_growth_yoy)

# Inspect the result
tail(df_gdp_clean, 6)


# Save the cleaned quarterly GDP target into data/processed/
saveRDS(df_gdp_clean, file = "data/processed/gdp_quarterly_clean.rds")

# Optional: also save a CSV for quick inspection in Excel
write.csv(df_gdp_clean, file = "data/processed/gdp_quarterly_clean.csv", row.names = FALSE)



library(readr)
library(dplyr)

# Read the first few rows
iip_raw <- read_csv("data/raw/raw_iip_monthly.csv", n_max = 10)
glimpse(iip_raw)

# Read full file and list unique indicators
iip_full <- readr::read_csv("data/raw/raw_iip_monthly.csv", show_col_types = FALSE)

# See the distinct series categories available
unique(iip_full$inds_prod_class_rn)


library(tidyr)
library(dplyr)
library(readr)

# Ingest and clean IIP
df_iip_clean <- read_csv("data/raw/raw_iip_monthly.csv", show_col_types = FALSE) %>%
  # Select only the columns that matter
  select(
    date = time_period,
    indicator = inds_prod_class_rn,
    value = obs_value
  ) %>%
  # Filter to the three key series
  filter(indicator %in% c("SEC_GEN_INDX", "SEC_MNF", "SEC_ELECTY")) %>%
  # Pivot from long to wide format
  pivot_wider(names_from = indicator, values_from = value) %>%
  # Clean column names to standard snake_case
  rename(
    iip_general = SEC_GEN_INDX,
    iip_mfg = SEC_MNF,
    iip_elec = SEC_ELECTY
  ) %>%
  arrange(date) %>%
  # Calculate 12-month YoY growth rates
  mutate(
    iip_gen_yoy  = (iip_general / lag(iip_general, 12) - 1) * 100,
    iip_mfg_yoy  = (iip_mfg / lag(iip_mfg, 12) - 1) * 100,
    iip_elec_yoy = (iip_elec / lag(iip_elec, 12) - 1) * 100
  )

# Save processed IIP dataset
saveRDS(df_iip_clean, file = "data/processed/iip_monthly_clean.rds")

# Inspect the result
head(df_iip_clean, 4)
tail(df_iip_clean, 4)


library(readr)

# Inspect the first 5 rows and column names of the new format
credit_new_raw <- read_csv("data/raw/raw_credit_new.csv", show_col_types = FALSE)
dim(credit_new_raw)
head(credit_new_raw[, 1:5], 5)

# Look at rows 5 to 12 across the first 6 columns to see where headers and sectors start
as.data.frame(credit_new_raw[5:12, 4:8])

# Find the exact row number where "Non-food" appears in any column
which(apply(credit_new_raw, 1, function(r) any(grepl("Non-food", r, ignore.case = TRUE))))



library(dplyr)
library(tidyr)
library(readr)
library(lubridate)

# Identify the column indices where the monthly data starts (c3 to the last column)
val_cols <- which(names(credit_new_raw) == "c3"):ncol(credit_new_raw)

# Extract Row 7 as Dates and Row 11 as Credit Values
dates_vec <- unlist(credit_new_raw[7, val_cols], use.names = FALSE)
credit_vec <- unlist(credit_new_raw[11, val_cols], use.names = FALSE)

# Construct a clean tidy data frame
df_credit_new <- tibble(
  date_raw = dates_vec,
  non_food_credit_raw = credit_vec
) %>%
  # Drop any empty trailing columns
  filter(!is.na(date_raw), !is.na(non_food_credit_raw)) %>%
  mutate(
    # Parse "18 January 2019" into standard Date
    date = dmy(date_raw),
    # Strip commas and convert to numeric ₹ Crores
    non_food_credit = parse_number(non_food_credit_raw)
  ) %>%
  select(date, non_food_credit) %>%
  arrange(date)

# Inspect head and tail of new format
head(df_credit_new, 3)
tail(df_credit_new, 3)

credit_old_raw <- read_csv("data/raw/raw_credit_old.csv", show_col_types = FALSE)

# Look at rows 5 to 12 across the first 6 columns
as.data.frame(credit_old_raw[5:12, 4:8])

# Find the row containing Non-food Credit
which(apply(credit_old_raw, 1, function(r) any(grepl("Non-food", r, ignore.case = TRUE))))




library(dplyr)
library(tidyr)
library(readr)
library(lubridate)

# --- 1. PARSE OLD FORMAT (2007 to 2018) ---
val_cols_old <- which(names(credit_old_raw) == "c3"):ncol(credit_old_raw)

dates_vec_old  <- unlist(credit_old_raw[7, val_cols_old], use.names = FALSE)
credit_vec_old <- unlist(credit_old_raw[10, val_cols_old], use.names = FALSE)

df_credit_old <- tibble(
  date_raw = dates_vec_old,
  non_food_credit_raw = credit_vec_old
) %>%
  filter(!is.na(date_raw), !is.na(non_food_credit_raw)) %>%
  mutate(
    date_parsed = dmy(date_raw),
    # Standardize to calendar month-end so it aligns with IIP
    date = ceiling_date(date_parsed, "month") - days(1),
    non_food_credit = parse_number(non_food_credit_raw)
  ) %>%
  select(date, non_food_credit) %>%
  # Keep historical data up to end of 2018
  filter(date < as.Date("2019-01-01"))

# --- 2. STANDARDIZE NEW FORMAT DATES (2019 to Present) ---
df_credit_new_aligned <- df_credit_new %>%
  mutate(
    # Standardize to calendar month-end
    date = ceiling_date(date, "month") - days(1)
  )

# --- 3. SPLICE TOGETHER & CALCULATE YoY CREDIT GROWTH ---
df_credit_clean <- bind_rows(df_credit_old, df_credit_new_aligned) %>%
  arrange(date) %>%
  # Deduplicate in case any month overlaps
  distinct(date, .keep_all = TRUE) %>%
  mutate(
    # 12-month YoY Credit Growth (%)
    credit_growth_yoy = (non_food_credit / lag(non_food_credit, 12) - 1) * 100
  )

# Save processed Credit series
saveRDS(df_credit_clean, file = "data/processed/credit_monthly_clean.rds")

# Quick verification
head(df_credit_clean, 4)
tail(df_credit_clean, 4)



library(readxl)

# 1. Check all sheet names in the PPAC file
ppac_sheets <- excel_sheets("data/raw/raw_ppac_fuel.xls")
print(ppac_sheets)

# 2. Preview the first 10 rows of Sheet 1
ppac_preview <- read_excel("data/raw/raw_ppac_fuel.xls", sheet = 1, col_names = FALSE, n_max = 10)
as.data.frame(ppac_preview[, 1:min(8, ncol(ppac_preview))])


# Inspect the top 15 rows of the 2023-24 sheet
fy_preview <- read_excel("data/raw/raw_ppac_fuel.xls", sheet = "2023-24", col_names = FALSE, n_max = 15)

# Show the first 8 columns
as.data.frame(fy_preview[, 1:min(8, ncol(fy_preview))])



library(readxl)
library(dplyr)
library(tidyr)
library(stringr)
library(lubridate)
library(purrr)

# 1. Identify all fiscal year sheets from 2013-14 onwards
all_sheets <- excel_sheets("data/raw/raw_ppac_fuel.xls")
fy_sheets <- grep("^[0-9]{4}-[0-9]{2}$", all_sheets, value = TRUE)
target_sheets <- fy_sheets[fy_sheets >= "2013-14"]

# 2. Define function to parse a single year's sheet
parse_ppac_sheet <- function(sheet_name) {
  raw <- read_excel("data/raw/raw_ppac_fuel.xls", sheet = sheet_name, col_names = FALSE)
  
  # Find row where month headers start (row with "APR")
  header_row_idx <- which(apply(raw, 1, function(r) any(str_trim(r) == "APR", na.rm = TRUE)))[1]
  
  # Extract month names (columns 2 through 13: APR to MAR)
  month_names <- toupper(str_trim(unlist(raw[header_row_idx, 2:13], use.names = FALSE)))
  
  # Find rows for HSD (Diesel) and MS (Petrol) in column 1
  hsd_row_idx <- which(str_trim(raw[[1]]) == "HSD")[1]
  ms_row_idx  <- which(str_trim(raw[[1]]) == "MS")[1]
  
  hsd_vals <- as.numeric(unlist(raw[hsd_row_idx, 2:13], use.names = FALSE))
  ms_vals  <- as.numeric(unlist(raw[ms_row_idx, 2:13], use.names = FALSE))
  
  start_year <- as.numeric(substr(sheet_name, 1, 4))
  
  # Construct tidy table for this financial year
  tibble(
    fy_sheet = sheet_name,
    month_abbr = month_names,
    diesel_hsd = hsd_vals,
    petrol_ms  = ms_vals
  ) %>%
    filter(!is.na(month_abbr), month_abbr %in% c("APR","MAY","JUN","JUL","AUG","SEP","OCT","NOV","DEC","JAN","FEB","MAR")) %>%
    mutate(
      month_num = match(month_abbr, c("JAN","FEB","MAR","APR","MAY","JUN","JUL","AUG","SEP","OCT","NOV","DEC")),
      cal_year = if_else(month_abbr %in% c("JAN","FEB","MAR"), start_year + 1, start_year),
      # Construct calendar month-end date
      date = ceiling_date(make_date(cal_year, month_num, 1), "month") - days(1)
    ) %>%
    select(date, diesel_hsd, petrol_ms)
}

# 3. Iterate over all fiscal sheets and stack together
df_fuel_clean <- map_dfr(target_sheets, parse_ppac_sheet) %>%
  arrange(date) %>%
  filter(!is.na(diesel_hsd)) %>%
  distinct(date, .keep_all = TRUE) %>%
  mutate(
    # 12-month YoY Growth Rates (%)
    diesel_yoy = (diesel_hsd / lag(diesel_hsd, 12) - 1) * 100,
    petrol_yoy = (petrol_ms / lag(petrol_ms, 12) - 1) * 100
  )

# Save processed Fuel dataset
saveRDS(df_fuel_clean, file = "data/processed/fuel_monthly_clean.rds")

# Quick verification
head(df_fuel_clean, 4)
tail(df_fuel_clean, 4)


library(readr)
library(dplyr)

trade_raw <- read_csv("data/raw/raw_trade_monthly.csv", show_col_types = FALSE)
glimpse(trade_raw)

# Look at rows 6 to 16 to see how Year (c1) and Month (c2) are structured
as.data.frame(trade_raw[6:16, c("row_no", "c1", "c2", "c3", "c4")])

library(dplyr)
library(tidyr)
library(readr)
library(stringr)
library(lubridate)

df_trade_clean <- trade_raw %>%
  # Keep only the data columns
  select(fy_raw = c1, month_raw = c2, exports_raw = c3, imports_raw = c4) %>%
  # Fill down fiscal year in case any NAs exist
  fill(fy_raw, .direction = "down") %>%
  # Keep only rows where month is a valid full English month
  filter(month_raw %in% month.name) %>%
  mutate(
    start_year = as.numeric(substr(fy_raw, 1, 4)),
    month_num  = match(month_raw, month.name),
    # Fiscal calendar conversion: Jan-Mar belongs to start_year + 1
    cal_year   = if_else(month_num %in% 1:3, start_year + 1, start_year),
    # Standardize to calendar month-end
    date       = ceiling_date(make_date(cal_year, month_num, 1), "month") - days(1),
    # Strip commas and parse numbers (US$ Millions)
    exports_usd = parse_number(exports_raw),
    imports_usd = parse_number(imports_raw)
  ) %>%
  select(date, exports_usd, imports_usd) %>%
  # CRITICAL: Sort chronologically before computing lags
  arrange(date) %>%
  distinct(date, .keep_all = TRUE) %>%
  mutate(
    # 12-month YoY Growth Rates (%)
    exports_yoy = (exports_usd / lag(exports_usd, 12) - 1) * 100,
    imports_yoy = (imports_usd / lag(imports_usd, 12) - 1) * 100
  )

# Save processed Trade dataset
saveRDS(df_trade_clean, file = "data/processed/trade_monthly_clean.rds")

# Quick verification
head(df_trade_clean, 4)
tail(df_trade_clean, 4)



library(dplyr)
library(purrr)

# 1. Load all processed monthly datasets
iip    <- readRDS("data/processed/iip_monthly_clean.rds") %>% select(date, iip_gen_yoy, iip_mfg_yoy, iip_elec_yoy)
fuel   <- readRDS("data/processed/fuel_monthly_clean.rds") %>% select(date, diesel_yoy, petrol_yoy)
trade  <- readRDS("data/processed/trade_monthly_clean.rds") %>% select(date, exports_yoy, imports_yoy)
credit <- readRDS("data/processed/credit_monthly_clean.rds") %>% select(date, credit_growth_yoy)

# 2. Join all series by date into one unified master panel
df_master_monthly <- iip %>%
  inner_join(fuel, by = "date") %>%
  inner_join(trade, by = "date") %>%
  inner_join(credit, by = "date") %>%
  arrange(date) %>%
  # Filter to our robust 10-year window (April 2014 to present)
  filter(date >= as.Date("2014-04-01"))

# 3. Save the master analytical panel
saveRDS(df_master_monthly, file = "data/processed/df_master_monthly.rds")

# Quick verification
glimpse(df_master_monthly)

library(readr)
library(dplyr)

iip_use_raw <- read_csv("data/raw/raw_iip_use_based.csv", show_col_types = FALSE)
glimpse(iip_use_raw)

# 1. Inspect the category names in column c1
as.data.frame(iip_use_raw[6:18, c("row_no", "c1")])

# 2. Search for the row containing "Non-durable"
which(apply(iip_use_raw, 1, function(r) any(grepl("Non-durable", r, ignore.case = TRUE))))







library(dplyr)
library(tidyr)
library(readr)
library(lubridate)

# Identify data columns (c2 to the last column)
val_cols_use <- which(names(iip_use_raw) == "c2"):ncol(iip_use_raw)

# Extract Row 6 (Dates) and Row 12 (Consumer Non-Durables)
dates_use_raw <- unlist(iip_use_raw[6, val_cols_use], use.names = FALSE)
vals_use_raw  <- unlist(iip_use_raw[12, val_cols_use], use.names = FALSE)

df_consumer_nondurables <- tibble(
  date_str = dates_use_raw,
  raw_val  = vals_use_raw
) %>%
  # Filter out empty cells or non-date strings
  filter(!is.na(date_str), grepl("^[0-9]{4}:[0-9]{2}", date_str)) %>%
  mutate(
    # Extract Year and Month from "2026:03 (MAR)"
    cal_year  = as.numeric(substr(date_str, 1, 4)),
    month_num = as.numeric(substr(date_str, 6, 7)),
    # Standardize to calendar month-end
    date      = ceiling_date(make_date(cal_year, month_num, 1), "month") - days(1),
    # Parse index value
    consumer_nondurables = parse_number(raw_val)
  ) %>%
  select(date, consumer_nondurables) %>%
  # CRITICAL: Sort chronologically before computing YoY lag
  arrange(date) %>%
  distinct(date, .keep_all = TRUE) %>%
  mutate(
    # 12-month YoY Growth (%)
    consumer_nondurables_yoy = (consumer_nondurables / lag(consumer_nondurables, 12) - 1) * 100
  )

# Save processed Consumer Non-Durables dataset
saveRDS(df_consumer_nondurables, file = "data/processed/consumer_nondurables_monthly.rds")

# Verification
head(df_consumer_nondurables, 4)
tail(df_consumer_nondurables, 4)


# Load all clean pieces
iip        <- readRDS("data/processed/iip_monthly_clean.rds") %>% select(date, iip_gen_yoy, iip_elec_yoy)
fuel       <- readRDS("data/processed/fuel_monthly_clean.rds") %>% select(date, diesel_yoy, petrol_yoy)
trade      <- readRDS("data/processed/trade_monthly_clean.rds") %>% select(date, exports_yoy, imports_yoy)
credit     <- readRDS("data/processed/credit_monthly_clean.rds") %>% select(date, credit_growth_yoy)
nondur     <- readRDS("data/processed/consumer_nondurables_monthly.rds") %>% select(date, consumer_nondurables_yoy)

# Unified Master Panel
df_master_monthly <- iip %>%
  inner_join(fuel, by = "date") %>%
  inner_join(trade, by = "date") %>%
  inner_join(credit, by = "date") %>%
  inner_join(nondur, by = "date") %>%
  arrange(date) %>%
  filter(date >= as.Date("2014-04-01"))

# Save the final analytical panel
saveRDS(df_master_monthly, file = "data/processed/df_master_monthly.rds")

# Quick check
glimpse(df_master_monthly)
