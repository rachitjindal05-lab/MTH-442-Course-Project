# Local-Currency Settlement in BRICS Trade: Time-Series Analysis

Empirical time-series study of currency settlement shifts in Russia's bilateral trade with BRICS partners (2013 Q1 – 2021 Q4), supplemented with all-partner invoicing evidence through 2023 from the IMF Global Trade Invoicing Currency Patterns Database (WP/2025/178) and context series on domestic payment rails (UPI, Pix) and global FX turnover (BIS Triennial Surveys).

## Repository Structure
- `raw/` — Original source workbooks, CSVs, and PDFs (verified via `data/input_manifest.csv`).
- `data/` — Cleaned datasets built by `scripts/01_build_dataset.py` plus four manually compiled benchmark tables (`data/manual_inputs_manifest.csv`).
- `scripts/` — `01_build_dataset.py` (data ingestion and quality filtering) and `02_brics_analysis.R` (econometric modelling, backtesting, bootstrap scenarios, and figures).
- `results/` — Generated summary tables (`*.csv`), figures (`fig1`–`fig9`), `session_info.txt`, `data_md5.csv`, and `run_log.txt`.

## Data Scope & Architecture
1. **Primary Quarterly Series (2013 Q1 – 2021 Q4, $T = 36$ quarters):** Bank of Russia foreign-trade settlement shares for Russia's trade with the BRICS aggregate, China, India, and the EU (non-BRICS comparator) across four currency buckets (`USD`, `EUR`, `RUB`, `OTHER`). All stationarity tests, Bai-Perron structural break tests, ARIMA/ETS/VAR(1) models, rolling-origin cross-validation, and moving-block bootstrap scenarios are estimated on these quarterly series.
2. **Annual Invoicing & Post-2021 All-Partner Panel (2008 – 2023):** Supplementary workbook from IMF Working Paper 2025/178 (Boz et al., August 2025 release), parsed into `data/imf_invoicing_panel.csv` and analyzed in Part F of `02_brics_analysis.R`. Because the IMF panel uses Bank of Russia settlement shares as Russia's proxy, it matches our 2013–2021 all-partner annual averages within 0.45 percentage points and extends Russia's all-partner series (including explicit RMB shares) through 2023.
3. **Contextual Series (Not Mixed into Settlement Models):** Monthly India UPI volumes/values, Brazil Pix transaction values, BIS Triennial Survey OTC FX turnover shares (2010–2025), and post-2022 bilateral trade totals.
4. **Display-Only Monthly Merge:** `data/brics_monthly_panel_DISPLAY_ONLY_quarterly_values_repeated.csv` repeats each quarterly settlement share across the three months of its quarter for visual alignment only. No model reads this file, as repeating quarterly observations would artificially triple the sample size.

## How to Run the Code and Get the Outputs

### 1. Prerequisites
| Tool | Version | Notes |
|---|---|---|
| Python | 3.9+ | needs the `openpyxl` package: `pip install openpyxl` |
| `pdftotext` | any | part of poppler (Linux: `sudo apt install poppler-utils`; macOS: `brew install poppler`; Windows: install poppler and add its `bin` folder to PATH). If missing, the script warns and keeps the existing BIS / Bank of Russia CSVs. |
| R | 4.3+ | `Rscript` must be on your PATH. Download from https://cran.r-project.org |
| R packages | see below | installed automatically on first run (internet needed) |

R packages used: `forecast`, `vars`, `tseries`, `strucchange`, `zoo`, `ggplot2`, `lmtest`, `urca`, `sandwich`, `MASS`. To install them yourself beforehand:

```r
install.packages(c("forecast","vars","tseries","strucchange","zoo","ggplot2","lmtest","urca","sandwich","MASS"))
```

### 2. Run everything with one command
Unzip the project, then from any folder:

```bash
python run_all.py          # on macOS/Linux use: python3 run_all.py
```

### 3. Or run the two steps separately
From the project root (the folder containing `raw/`, `data/`, `scripts/`, `results/`):

```bash
python3 -I scripts/01_build_dataset.py raw data      # Step 1: rebuild data/ from raw/
Rscript scripts/02_brics_analysis.R data results     # Step 2: models, tables, figures -> results/
```

If you omit the folder arguments, both scripts default to `raw/`, `data/` and `results/` next to `scripts/`.

### 4. What you get
Step 1 writes the cleaned CSVs to `data/` (it prints `built 15 files ...`). Step 2 writes to `results/`:
- **Tables** `A0`-`A9` (stationarity, structural breaks, backtests, VAR/Granger, bootstrap scenarios, diagnostics), `B` (post-2022 plausibility checks), `C` (UPI/Pix), `D` (BIS shares), `E1` (currency decomposition), `F1`-`F6` (IMF panel, Russia 2008-2023, Chow test).
- **Figures** `fig1`-`fig9` (PNG).
- **Provenance** `run_log.txt` (full console output, if you capture it, see below), `session_info.txt`, `data_md5.csv`.

To save the console output as the run log:

```bash
Rscript scripts/02_brics_analysis.R data results > results/run_log.txt 2>&1
```

A full run takes a few minutes, mostly the bootstrap (B = 4,000 draws, seed 2026).

### 5. Checking your run
The analysis is deterministic (fixed seed), so your `results/*.csv` should match the files shipped in this project exactly when using the same package versions (see `REPRODUCIBILITY.md`). Tiny numerical differences are possible with other R or package versions.

### 6. Troubleshooting
- **`Rscript: command not found`**: install R and add it to PATH, then reopen the terminal.
- **R package install fails**: install the packages manually (command above) and re-run.
- **`manually maintained input missing`**: keep the four hand-compiled CSVs in `data/` (`published_benchmarks_post2022.csv`, `bilateral_trade_published.csv`, `upi_recovered_from_press.csv`, `bis_2025_survey_shares.csv`); do not delete `data/` before Step 1.
- **`pdftotext` warning**: harmless; install poppler if you want those two tables rebuilt from the PDFs.

