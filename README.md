# High-Frequency Indian Economic Activity Index & GDP Nowcasting Framework

An econometric tracking and mixed-frequency nowcasting pipeline for Indian Quarterly Real GDP YoY Growth using an 8-indicator balanced monthly panel (2014–2026).

---

## 1. Macroeconomic Motivation & Architecture
Official Indian Real GDP estimates from the Ministry of Statistics and Programme Implementation (MoSPI) are released with an approximate 60-day lag. To bridge this information gap, this project constructs a two-stage nowcasting engine:

1. **Dimensionality Reduction (Factor Extraction):** Compresses an 8-variable balanced panel across 4 macroeconomic pillars into a single latent monthly Activity Index ($PC_1$) via Principal Component Analysis (PCA).
2. **Mixed-Frequency Bridge Equation:** Maps the monthly activity index to official MoSPI Quarterly Real GDP YoY growth via an OLS bridge model controlling for crisis-period structural breaks.

---

## 2. Macroeconomic Indicators & Pillar Taxonomy
The dataset spans a balanced 144-month horizon (April 2014 to March 2026) with zero missing observations:

| Pillar | Indicator | Source | Frequency | Transformation | Macro Channel |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Capex & Industry** | Headline General IIP | RBI DBIE / MoSPI | Monthly | 12-Month YoY % | Factory-gate output / Industrial GVA |
| **Capex & Industry** | Electricity Generation IIP | RBI DBIE / MoSPI | Monthly | 12-Month YoY % | Heavy baseload power demand |
| **Capex & Logistics**| High-Speed Diesel (HSD) | PPAC | Monthly | 12-Month YoY % | Commercial freight trucking & earthmoving |
| **Consumption** | Motor Spirit (Petrol MS) | PPAC | Monthly | 12-Month YoY % | Personal urban/semi-urban mobility |
| **Consumption** | Consumer Non-Durables IIP | RBI DBIE / MoSPI | Monthly | 12-Month YoY % | Essential FMCG / staples consumption |
| **External Trade** | Merchandise Exports | Ministry of Commerce | Monthly | 12-Month YoY % | Global foreign absorption channel |
| **External Trade** | Merchandise Imports | Ministry of Commerce | Monthly | 12-Month YoY % | Domestic absorption of intermediate inputs |
| **Financial Sector**| Non-Food Bank Credit | RBI DBIE | Monthly Snap | 12-Month YoY % | Corporate capex & banking credit impulse |

---

## 3. Econometric Diagnostics & Outlier Treatment
* **Collinearity & Leverage:** Diagnostic checks comparing Pearson correlation vs. Spearman rank correlation revealed that the April 2020 national lockdown and subsequent April 2021 base-effect spikes introduced artificial high-leverage collinearity (e.g., Petrol vs. Exports Pearson $= 0.67$ vs. Spearman $= -0.02$).
* **Institutional Winsorization:** To remove tail leverage without subjective masking, we implemented the institutional **McCracken & Ng (FRED-MD)** standard using Median Absolute Deviation ($k = 3.5 \times \text{MAD}$):
  $$\text{Bounds} = \text{Median}(X) \pm 3.5 \times \text{MAD}(X)$$
* **Stationarity Verification:** Unit root testing confirmed that 12-month YoY differencing stripped out stochastic linear trends ($I(1) \rightarrow I(0)$) while preserving business-cycle cyclicality.

---

## 4. Key Empirical Findings

### A. Dimensionality Reduction (PCA)
* **Variance Explained:** The first principal component ($PC_1$) accounts for **$47.0\%$ of total panel variance**, confirming a dominant common business cycle across Indian real activity.
* **Factor Loadings:** Physical capital formation and industrial velocity lead the index with the heaviest weights:
  * `iip_gen_yoy`: $0.460$
  * `diesel_yoy`: $0.423$
  * `iip_elec_yoy`: $0.396$
  * Bank credit ($0.078$) received a minor weight, reflecting its slower multi-year stock adjustment relative to high-frequency monthly physical flows.

### B. Bridge Equation Estimation
$$\widehat{\text{Real GDP YoY}}_t = 6.67 + 2.21 \times (\text{Activity Index}_t) - 16.00 \times D_{\text{COVID}} + \varepsilon_t$$
* **Baseline Growth ($\beta_0$):** $6.67\%$ ($t = 18.82$, $p < 2 \times 10^{-16}$), naturally uncovering India's long-run potential growth.
* **Sensitivity ($\beta_1$):** $+2.21$ percentage points of GDP growth per $1.0\sigma$ increase in the monthly index ($t = 8.21$, $p = 2.41 \times 10^{-10}$).
* **Explanatory Power:** Multiple $R^2 = 84.1\%$ (Adjusted $R^2 = 83.3\%$).
* **Out-of-Crisis Error:** $\text{RMSE} = 2.31\%$, $\text{MAE} = 1.82\%$ across 12 years.

---

## 5. Structural Caveats & Future Extensions
1. **The Services Gap:** Indian GDP is roughly 54% Services (Trade, Hotels, Transport, Financial, Real Estate, Professional Services). While diesel and petrol proxy mobility and physical logistics, incorporating high-frequency digital metrics (UPI transaction volumes, GST e-way bills, air passenger traffic) would strengthen the tertiary sector footprint.
2. **GVA vs. GDP (Net Indirect Taxes Wedge):** In post-2023 national accounts, high tax collections and declining subsidies created a divergence between Gross Value Added (GVA) and Headline GDP. Factor models based on physical activity naturally correlate more tightly with GVA.