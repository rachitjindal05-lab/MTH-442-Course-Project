# MTH-442-Course-Project
# De-Dollarisation in Russia's BRICS Trade: A Time-Series Analysis

Time-series study of how fast the US dollar left Russia's trade settlements with BRICS partners (2013 Q1 – 2021 Q4), and how sharply the post-2021 data broke from that trend. Built for **MTH442: Time Series Analysis**, IIT Kanpur, under Prof. Amit Mitra.

**Authors:** Manish Kumar Meena, Rachit Jindal, Yagnesh Bonnada, Anuska Keshri

![USD share and bootstrap scenarios](results/fig1_usd_share_scenarios.png)

## Key findings

| Finding | Result |
|---|---|
| Dollar share of Russian export receipts from BRICS, 2013 Q1 → 2021 Q4 | **95.8% → 35.8%** (−60 pp) |
| Dollar share of import payments from BRICS | 89.1% → 59.8% (−29 pp) |
| Where the lost export dollar share went | Euro 43.2 pp, rouble 12.5 pp, "other" (incl. yuan, rupee) 4.3 pp |
| Import drift, 95% moving-block bootstrap interval | −7.7 to −2.4 pp/year (well estimated) |
| Export drift, 95% bootstrap interval | −27.2 to +3.3 pp/year (includes zero, so weakly identified) |
| Post-2021 break (IMF panel, all partners), export USD share | 54.5% (2021) → 22.9% (2023) |
| Chow predictive-failure test vs. pre-2022 trend | Exports F = 19.41 (p = 1.7e-4); imports F = 54.22 (p = 9.8e-7) |

Before 2022, moving away from the dollar mostly meant moving to the euro, not to the yuan or rupee. The yuan only became a major invoicing currency after 2022, reaching 26.3% of Russian exports and 32.4% of imports by 2023.

## What this project does

- **Data pipeline:** rebuilds all cleaned datasets from raw Bank of Russia, IMF, NPCI, BCB and BIS files, with SHA-256 / MD5 checksums for every input and output.
- **Data validation:** checks that all 900 group-quarters sum to 100% (±0.10 pp). It also cross-checks a surprising 2020 Q4 euro-share spike (euro 79.5%, dollar 12.6%) against Bloomberg and Interfax reports, and keeps the observation after confirming it is genuine.
- **Modelling on the logit scale:** ADF/KPSS/PP stationarity tests, Bai–Perron structural breaks, ARIMA, ETS (including damped trend), and VAR(1) with pulse dummies and Granger tests.
- **Honest forecast evaluation:** rolling-origin cross-validation (`tsCV`) at 1, 4 and 8-quarter horizons, plus a split-sample selection check. Picking the best model after seeing the results beats a random walk by more than 10% in 14 of 24 cases. Choosing on the early sample and scoring on the late one cuts that to 3 of 24, which shows how misleading model ranking is with 36 observations.
- **Uncertainty:** moving-block bootstrap (block length 4, B = 4,000, seed 2026) for drift intervals and "what if the old trend continued" scenarios.
- **Post-2021 extension:** annual IMF invoicing panel (WP/2025/178) for Russia through 2023, with a Chow predictive-failure test at 2022.
- **Context series (not mixed into the settlement models):** India's UPI (local linear trend model, 12-month hold-out MAPE 4.02% vs. 13.44% for random walk with drift), Brazil's Pix, and BIS Triennial FX turnover shares for BRICS currencies.

## Repository structure

```
.
├── run_all.py              # one-command pipeline (Step 1 + Step 2, logs to results/run_log.txt)
├── scripts/
│   ├── 01_build_dataset.py # ingest raw/ → clean CSVs in data/
│   └── 02_brics_analysis.R # models, backtests, bootstrap, tables, figures
├── raw/                    # original source workbooks, CSVs and PDFs
├── data/                   # cleaned datasets + manifests (input_manifest.csv, manual_inputs_manifest.csv)
├── results/                # tables A0–A9, B, C, D, E1, F1–F6; figures fig1–fig9; session_info.txt
├── DATA_DICTIONARY.md      # variable definitions and units
├── REPRODUCIBILITY.md      # environment, seeds, CV conventions
├── CHANGELOG.md
└── MTH 442 Report Group 01.pdf   # full written report
```

## Data

| Dataset | Source | Coverage | Role |
|---|---|---|---|
| Currency of settlement by partner group | Bank of Russia (`cur_str.xlsx`, Apr 2022 vintage) | Quarterly, 2013 Q1 – 2021 Q4 (T = 36) | **Main modelling data** |
| Invoicing-currency shares | IMF WP/2025/178 (Boz et al.) | Annual, 131 country codes | Post-2021 break test |
| Post-2022 settlement benchmarks | TASS, Bloomberg Law, Cbonds, RBA | 2022–2026 | Plausibility check only |
| UPI monthly transactions | NPCI | Jun 2021 – Sep 2026 | Context |
| Pix transaction value | Banco Central do Brasil | Oct 2024 – Aug 2026 | Context |
| OTC FX turnover | BIS Triennial Survey | 2010, 2022, 2025 | Context |

Missing observations are never interpolated. UPI's eight missing April/May months are left as `NA` in estimation, and press-recovered values are used only in a sensitivity check (`data/excluded_observations.csv`).

> **Note:** `data/brics_monthly_panel_DISPLAY_ONLY_quarterly_values_repeated.csv` repeats each quarterly value across three months for plotting only. Using it in a model would triple the sample size (108 rows instead of 36). The scripts skip it.

## Quick start

**Requirements:** Python 3.9+ (`pip install openpyxl`), `pdftotext` (poppler-utils, optional), R 4.3+. R packages are installed automatically on first run: `forecast`, `vars`, `tseries`, `strucchange`, `zoo`, `ggplot2`, `lmtest`, `urca`, `sandwich`, `MASS`.

```bash
python run_all.py          # use python3 on macOS/Linux
```

Or run the steps separately from the project root:

```bash
python3 -I scripts/01_build_dataset.py raw data
Rscript scripts/02_brics_analysis.R data results
```

A full run takes a few minutes, mostly the bootstrap. The analysis is deterministic (seed 2026), so `results/*.csv` should match the shipped files exactly on the same package versions. See [REPRODUCIBILITY.md](REPRODUCIBILITY.md).

## Limitations

- 36 quarters is a small sample. It weakens every test, and export-side results should be treated as exploratory.
- The data cover Russia only, so nothing here speaks to trade among other BRICS members.
- Partner-level Bank of Russia data end in 2021 Q4. The IMF panel measures invoicing rather than settlement and has no partner breakdown.
- UPI, Pix and BIS series describe domestic retail payments and global FX trading, not cross-border goods settlement.
- Deep-learning models (e.g. LSTMs) were deliberately not used, since they would overfit at this sample size.

## Future work

Model the post-2022 Bank of Russia tables (unfriendly vs. rouble vs. friendly currencies), match bilateral trade from UN Comtrade/IMF DOTS to settlement shares, and add explanatory variables such as exchange-rate volatility, inflation differentials, commodity prices and CIPS/SWIFT yuan activity.

## Citation

Manish Kumar Meena, Rachit Jindal, Yanesh Bonnada & Anuska Keshri (2026). *Local-Currency Settlement in BRICS Trade: Time-Series Analysis*. MTH442 course project, IIT Kanpur.
