# Reproducibility Guide

## Software Environment
- **R 4.3.3** on Ubuntu 24.04 (`x86_64`)
  - Core packages: `forecast` (8.21.1), `vars` (1.6-1), `tseries` (0.10-55), `strucchange` (1.5-3), `zoo` (1.8-12), `ggplot2` (3.4.4)
  - Supporting packages: `lmtest` (0.9-40), `urca` (1.3-3), `sandwich` (3.1-0), `MASS` (7.3-60.0.1)
  - Full session state is recorded in `results/session_info.txt`.
- **Python 3** with `openpyxl` and `pdftotext` (`poppler-utils`).

## Execution Order
Run both scripts from the repository root:

```bash
python3 -I scripts/01_build_dataset.py raw data
Rscript scripts/02_brics_analysis.R data results
```

## Provenance & Verification Notes
- **Random Seed:** Fixed at `2026` in `scripts/02_brics_analysis.R` for all moving-block bootstrap routines (block length $l = 4$, $B = 4,000$ draws).
- **Automated Rebuild vs. Manual Tables:** `scripts/01_build_dataset.py` rebuilds all CSVs in `data/` directly from `raw/` except four hand-compiled literature/press tables (`published_benchmarks_post2022.csv`, `bilateral_trade_published.csv`, `upi_recovered_from_press.csv`, and `bis_2025_survey_shares.csv`). The script verifies the presence of those four tables and writes their row counts, source URLs, and SHA-256 digests to `data/manual_inputs_manifest.csv`.
- **Checksums:** Raw input SHA-256 hashes are logged in `data/input_manifest.csv`, and MD5 digests of all processed CSVs in `data/` are written to `results/data_md5.csv`.
- **Rolling-Origin Cross-Validation Convention:** In `forecast::tsCV`, forecast errors are indexed by the forecast origin row $o$, where the target observation is $t = o + h$. Origins begin at observation 17 (2017 Q1); early origins correspond to $o \le 24$ (through 2018 Q4, $n_{\text{early}} = 8$) and late origins correspond to $o \ge 25$ ($n_{\text{late}} = 11, 8, 4$ at horizons $h = 1, 4, 8$).
