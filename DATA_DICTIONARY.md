# Data Dictionary

All processed files reside in `data/`. No missing values are interpolated or synthetically imputed; absent observations remain blank (`NA`) and incomplete trailing periods are logged in `data/excluded_observations.csv`. Raw file SHA-256 checksums are recorded in `data/input_manifest.csv`.

## 1. Bank of Russia Settlement Structure (`raw/cur_str.xlsx`, vintage 7 April 2022)
Quarterly currency composition of Russian foreign-trade settlements (% of total receipts or payments), 2013 Q1 – 2021 Q4 ($T = 36$ quarters).
- Russian labels in source workbook: `"Поступления"` = export receipts; `"Перечисления"` = import payments.
- Partner groups (`group`): `ALL`, `FAR_ABROAD`, `EU`, `BRICS`, `CHINA`, `INDIA`, `TURKEY`, `CIS`, `EAEU`, `BELARUS`, `KAZAKHSTAN`, `ARMENIA`, `KYRGYZSTAN`.
- Currency buckets (`currency`): `RUB`, `USD`, `EUR`, `OTHER` (the four shares sum to $100 \pm 0.10$ percentage points in all 900 complete group-quarters).
- Output files:
  - `bank_of_russia_currency_structure_quarterly_long.csv`: Long format (`flow`, `group`, `currency`, `year`, `quarter`, `share_pct`).
  - `bank_of_russia_brics_settlement_quarterly.csv`: Wide format for the `BRICS` partner group (`export_rub_pct`, `export_usd_pct`, etc.).

## 2. IMF Global Trade Invoicing Currency Panel (`raw/Boz et al. (2025) ... IMF WP Data.xlsx`, 29 August 2025 release)
Annual share of merchandise exports and imports invoiced in `USD`, `EUR`, `CNY`, and the economy's `home` currency from IMF Working Paper 2025/178 (Boz, Brüggen, Casas, Georgiadis, Gopinath, and Mehl, 2025).
- Supplementary ZIP SHA-256: `18f707d3dcd81b4ae7367694b5e8328c51114bc8c9505e5ee868ccba70621c4a`
- Workbook SHA-256: `45f6deb20492d1a480eceb8b2895bfa21ab76287060b3fb5065c98c4b2b982a2`
- Output file: `imf_invoicing_panel.csv` (`iso3`, `imfcode`, `year`, `export_usd`, `export_eur`, `export_cny`, `export_home`, `import_usd`, `import_eur`, `import_cny`, `import_home`).
- Coverage notes: 131 ISO-3 country codes, 4,716 rows, 1,953 country-years with non-missing values. For Russia (2008–2023), the dataset uses Bank of Russia all-partner settlement shares as the invoicing proxy. Brazil covers 1997–2023, India covers 1991–2014, South Africa has 9 export years (2003, 2017–2024), and China, Iran, Egypt, the UAE, and Ethiopia are absent.

## 3. NPCI Unified Payments Interface (`raw/Product-Statistics-UPI*.xlsx`)
- Output file: `upi_monthly.csv`
- Columns: `month` (`YYYY-MM`), `upi_volume_mn` (million transactions), `upi_value_cr` (crore INR; $1\text{ crore} = 10^7\text{ INR}$), `upi_avg_daily_volume_mn`, `upi_value_bn_inr` ($\text{crore} \times 0.01$), `upi_status` (`ok` or `MISSING_IN_UPLOAD` for April and May of 2022–2025).
- Partial month exclusion: October 2026 covers roughly 8 of 31 days (`volume / avg_daily_volume`) and is excluded from modelling.

## 4. Banco Central do Brasil Pix (`raw/valor-das-transaes-pix.csv`)
- Output file: `pix_monthly.csv`
- Columns: `month` (`YYYY-MM`), `pix_value_outside_spi`, `pix_value_spi`, `pix_value_total` (R$ billion), `pix_status` (`ok` or `excluded_incomplete` for September 2026 where outside-SPI settlement is blank).

## 5. BIS OTC FX Turnover (`raw/202210-commentary-otc-derivatives.pdf` & 2025 Survey)
- `bis_otc_fx_turnover_by_currency_triennial.csv`: Average daily turnover (USD billion) and percentage share of the 200% two-sided total for `USD`, `EUR`, `CNY`, `INR`, `BRL`, `RUB`, and `ZAR` across the 2010, 2013, 2016, 2019, and 2022 surveys.
- `bis_2025_survey_shares.csv`: April 2025 Triennial Survey shares (published 30 September 2025). `USD`, `EUR`, and `CNY` are exact headline shares; `INR`, `BRL`, `ZAR`, and `RUB` are approximated from the BIS annex daily averages divided by total daily turnover (USD 9.6 trillion).

## 6. Additional Reference & Manifest Files
- `published_benchmarks_post2022.csv`: Post-2022 all-partner settlement shares reported by TASS, Bloomberg Law, Cbonds, Asia Business Daily, and the RBA Bulletin.
- `bilateral_trade_published.csv`: Annual bilateral merchandise trade totals (USD billion) for China–Russia (2022–2025) and India–Russia (FY2021–22 and FY2023–24).
- `upi_recovered_from_press.csv`: Press-reported NPCI UPI volumes and values for the eight missing April/May months (2022–2025), used exclusively for the C2 sensitivity check.
- `cbr_official_rates_2026-10-10.csv`: Single-day Bank of Russia official exchange-rate snapshot (reference only; not used in time-series models).
- `brics_monthly_panel_DISPLAY_ONLY_quarterly_values_repeated.csv`: Display-only monthly alignment file where each quarterly settlement share is repeated across three months (`bor_quarterly_value_repeated_over_3_months = 1`). Not read by any analysis script.
- `input_manifest.csv` & `manual_inputs_manifest.csv`: Cryptographic SHA-256 manifests for raw and manually compiled inputs.

## 7. Econometric & Validation Conventions
- **Logit Transformation:** Each USD share $s_t \in (0, 100)$ is modelled on the unbounded log-odds scale $y_t = \ln\!\left(\frac{s_t/100}{1 - s_t/100}\right)$, with forecasts mapped back to percentage shares via $\hat{s}_{t+h} = \frac{100}{1 + \exp(-\hat{y}_{t+h})}$.
- **Percentage-Point RMSE & Skill:** Forecast error at origin $o$ and horizon $h$ is evaluated in percentage points at the target date $t = o + h$, and out-of-sample skill relative to the random walk benchmark is $\text{Skill}_h = 1 - \frac{\text{RMSE}_{\text{model},h}}{\text{RMSE}_{\text{RW},h}}$.
- **Annualized Drift at 50% Share:** Quarterly logit changes $\Delta y_t$ have annualized logit drift $4 \overline{\Delta y}$; evaluated at the midpoint share $s = 50\%$ (where $\frac{ds}{dy} = 25$ percentage points per logit unit), the annualized slope in percentage points is $4 \times 25 \overline{\Delta y} = 100 \overline{\Delta y}$.
