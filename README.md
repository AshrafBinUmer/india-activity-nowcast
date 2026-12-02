# High-Frequency Indian Economic Activity Index & Real GDP Nowcasting Framework

An econometric tracking and mixed-frequency nowcasting pipeline for Indian Quarterly Real GDP YoY Growth using an 8-indicator balanced monthly panel (2014–2026).

------------------------------------------------------------------------

## 1. Executive Summary & Architecture

Official Indian Real GDP estimates from the Ministry of Statistics and Programme Implementation (MoSPI) are published with a \~60-day lag. To bridge this information gap, this project constructs a two-stage nowcasting engine:

1.  **Dimensionality Reduction (Static Factor Model):** Compresses an 8-indicator balanced panel across 4 macroeconomic pillars into a single latent monthly Activity Index ($PC_1$) via Principal Component Analysis (PCA).
2.  **Mixed-Frequency Nowcasting (U-MIDAS & Bridge Equations):** Maps intra-quarter monthly activity to official MoSPI Quarterly Real GDP YoY growth, evaluated under both strict expanding-window Out-of-Sample (OOS) backtesting and Unrestricted MIDAS (U-MIDAS) information flows.

Monthly Indicators (8) ──\> FRED-MD MAD Winsorization ──\> Factor Model (PC1: 47% Var) │ MoSPI Real GDP YoY \<── U-MIDAS / Recursive OOS Bridge Equation \<─┘ 


## 2. Macroeconomic Taxonomy & Data Architecture
The pipeline tracks a balanced 144-month horizon (April 2014 to March 2026) with zero missing observations:

| Pillar | Indicator | Source | Frequency | Transformation | Macroeconomic Channel |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Capex & Industry** | Headline General IIP | RBI DBIE / MoSPI | Monthly | 12-Month YoY % | Factory-gate output / Industrial GVA |
| **Capex & Industry** | Electricity Generation IIP | RBI DBIE / MoSPI | Monthly | 12-Month YoY % | Heavy baseload power demand |
| **Capex & Logistics**| High-Speed Diesel (HSD) | PPAC | Monthly | 12-Month YoY % | Commercial freight trucking & construction |
| **Consumption** | Motor Spirit (Petrol MS) | PPAC | Monthly | 12-Month YoY % | Personal urban/semi-urban mobility |
| **Consumption** | Consumer Non-Durables IIP | RBI DBIE / MoSPI | Monthly | 12-Month YoY % | Essential FMCG / household staples |
| **External Trade** | Merchandise Exports | Ministry of Commerce | Monthly | 12-Month YoY % | Foreign absorption / global trade cycle |
| **External Trade** | Merchandise Imports | Ministry of Commerce | Monthly | 12-Month YoY % | Domestic absorption of intermediate inputs |
| **Financial Sector**| Non-Food Bank Credit | RBI DBIE | Monthly Snap | 12-Month YoY % | Corporate capex & banking credit impulse |

---

## 3. Econometric Diagnostics & Outlier Treatment
* **Tail-Leverage Diagnostics:** Comparing Pearson ($r$) vs. Spearman rank ($\rho$) correlations identified artificial COVID-19 co-movement (e.g., Petrol vs. Exports Pearson $r = 0.67$ vs. Spearman $\rho = -0.02$).
* **Institutional Winsorization:** To remove tail leverage without subjective masking, we implemented the institutional **McCracken & Ng (FRED-MD)** standard using Median Absolute Deviation ($k = 3.5 \times \text{MAD}$):
  $$\text{Bounds} = \text{Median}(X) \pm 3.5 \times \text{MAD}(X)$$
* **Stationarity Verification:** Augmented Dickey-Fuller (ADF) testing confirmed that 12-month YoY differencing stripped out stochastic linear trends ($I(1) \rightarrow I(0)$).

---

## 4. Factor Model Estimation (PCA)
* **Variance Explained:** The first principal component ($PC_1$) accounts for **$47.0\%$ of total panel variance**, confirming a dominant common business cycle across Indian real economic activity.
* **Factor Loadings:** Capital formation and physical transport lead the index:
  * `iip_gen_yoy`: $0.460$ | `diesel_yoy`: $0.423$ | `iip_elec_yoy`: $0.396$
  * `credit_growth_yoy` ($0.078$) received a minor weight, reflecting its slower multi-year stock adjustment relative to high-frequency monthly physical flows.

---

## 5. Bridge Equation, Serial Correlation & Sub-Sample Transparency

### A. Newey–West (HAC) Robustness
To account for the overlapping 12-month YoY growth horizons inducing serial correlation, the bridge equation is evaluated with **Newey–West (HAC)** robust standard errors (lag truncation = 4):

$$\widehat{\text{Real GDP YoY}}_t = 6.67 + 2.21 \times (\text{Activity Index}_t) - 16.00 \times D_{\text{COVID}} + \varepsilon_t$$

* **Baseline Potential Growth ($\beta_0$):** $6.67\%$ ($t_{\text{HAC}} = 15.71$, $p < 2 \times 10^{-16}$).
* **Activity Sensitivity ($\beta_1$):** $+2.21$ pp of GDP growth per $1.0\sigma$ increase in activity ($t_{\text{HAC}} = 4.95$, $p = 1.18 \times 10^{-5}$).
* **Durbin–Watson Diagnostic:** $DW = 1.60$ ($p = 0.076$), failing to reject the null of no residual autocorrelation.

### B. Sub-Sample Reality Check (Excluding COVID Dummy Leverage)
To guarantee empirical honesty, model accuracy is evaluated across non-crisis sub-samples without dummy assistance:

| Sub-Sample Period | N (Quarters) | Standalone $R^2$ | RMSE | MAE |
| :--- | :---: | :---: | :---: | :---: |
| **Pre-COVID Baseline (2014–2019)** | 23 | **$30.9\%$** | **$1.58\%$** | **$1.29\%$** |
| **Post-COVID Normalization (2022–2026)** | 15 | **$43.0\%$** | **$2.06\%$** | **$1.81\%$** |
| **Full Sample (In-Sample Fit)** | 46 | $84.1\%$ | $2.31\%$ | $1.82\%$ |

![Real GDP Nowcast vs Actual](output/gdp_nowcast_actual_vs_fitted.png)

---

## 6. Strict Expanding-Window Out-of-Sample (OOS) Backtest
To eliminate look-ahead bias, we conducted an expanding-window recursive backtest (2019–2026). At each quarterly step $t$, the pipeline **re-estimated MAD boundaries, re-extracted PCA loadings, and re-fitted the Bridge Equation** using *only* historical data available at time $t$, forecasting quarter $t+1$ strictly out-of-sample.

### OOS Scorecard vs. Naive AR(1) Benchmark:
| Model Architecture | OOS RMSE | OOS MAE | Diebold–Mariano Test ($p$-value) |
| :--- | :---: | :---: | :---: |
| **High-Frequency Bridge Nowcast (OOS)** | **$3.42\%$** | **$2.73\%$** | **$\text{DM} = -1.09$ ($p = 0.143$)** |
| **Naive AR(1) GDP Benchmark** | $11.60\%$ | $4.53\%$ | — |

*Key Finding:* While the naive autoregressive benchmark suffered from a "rear-view mirror collapse" (forecasting an erroneous $-60\%$ drop in late 2020), the high-frequency factor model recognized contemporaneous reopening dispatches, reducing out-of-sample RMSE by **over 70%**.

![Strict Out-of-Sample Backtest](output/plot_oos_backtest.png)

---

## 7. Intra-Quarter Precision Curve (Unrestricted U-MIDAS)
In real-time policy and trading environments, nowcasts update sequentially as monthly data arrives. Using an **Unrestricted U-MIDAS** specification, we evaluate forecast error reduction inside the quarter:

$$\text{RMSE}_{\text{Month 1}} \longrightarrow \text{RMSE}_{\text{Month 2}} \longrightarrow \text{RMSE}_{\text{Month 3}}$$

| Information Set | Timing | Operational Context | In-Sample RMSE | In-Sample MAE |
| :--- | :---: | :--- | :---: | :---: |
| **Month 1 (Preliminary)** | Day +30 | Only 1st month high-frequency dispatches available | **$2.22\%$** | $1.76\%$ |
| **Month 2 (Intermediate)** | Day +60 | 1st and 2nd month indicators observed | **$1.98\%$** | $1.52\%$ |
| **Month 3 (Final Nowcast)** | Day +90 | Full quarter indicators observed (pre-MoSPI) | **$1.95\%$** | $1.47\%$ |

![Intra-Quarter Precision Curve](output/plot_intraquarter_rmse.png)

---

## 8. Repository Structure & Reproducibility
```text
india-activity-nowcast/
├── data/
│   ├── raw/                 # Raw MoSPI, PPAC, and RBI DBIE source files
│   └── processed/           # Spliced monthly panel & model RDS artifacts
├── output/
│   ├── gdp_nowcast_actual_vs_fitted.png   # Full-sample fit vs. actual GDP
│   ├── plot_oos_backtest.png              # Expanding-window OOS vs. AR(1)
│   ├── plot_intraquarter_rmse.png         # U-MIDAS precision curve (M1->M3)
│   ├── plot_monthly_activity_index.png    # Monthly PC1 vs. 3MMA trend
│   └── plot_quarterly_gdp_vs_activity.png # Standardized quarterly tracking
├── scripts/
│   ├── 01_ingest_gdp.R      # MoSPI GDP ingestion & fiscal quarter mapping
│   ├── 01_ingest_monthly.R  # 8 monthly indicators -> 144-month balanced panel
│   ├── 02_clean.R           # FRED-MD MAD winsorization & ADF stationarity tests
│   ├── 03_pca_index.R       # PCA factor extraction & sign alignment
│   ├── 04_nowcast_bridge.R  # Bridge equation, Newey-West HAC, sub-sample stats
│   ├── 05_live_nowcast.R    # Real-time operational nowcasting engine (CI bands)
│   ├── 06_oos_backtest.R    # Recursive expanding-window OOS loop vs. AR(1)
│   └── 07_umidas_nowcast.R  # Unrestricted U-MIDAS intra-quarter precision curve
├── README.md                # Project documentation & empirical analysis
└── .gitignore               # Clean repository hygiene
