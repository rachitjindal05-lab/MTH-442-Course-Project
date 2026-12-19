# Changelog (10 November 2026)
- F6 predictive-failure test: replaced the naive statistic (mean squared forecast error / residual variance; F = 30.87 exports, 71.68 imports) by the standard Chow predictive-failure F = ((RSS_all - RSS_pre)/n2) / (RSS_pre/(n1-2)): exports F = 19.41, p = 1.74e-04; imports F = 54.22, p = 9.78e-07 (14 pre-2022 years, 2 post). Verified independently in Python.
- Only results/F6_chow_predictive_failure_2022.csv and results/run_log.txt changed; all other result and data files are byte-identical.

# Changelog (13 November 2026) - portability fixes, no change to any number
- 02_brics_analysis.R: auto-installs missing R packages (clear error if that fails); default data/results folders are resolved from the script location, so it runs from any working directory.
- 01_build_dataset.py: pdftotext output is decoded as UTF-8 (fixes Windows/locale crashes); if pdftotext is missing it warns and keeps the existing BIS / CBR CSVs instead of crashing; ignores .DS_Store / ~$ lock files in raw/; default folders resolved from the script location.
- Added run_all.py (one command: python run_all.py). Re-ran everything in a clean environment (R 4.3.3, vars 1.6-1, forecast 8.21.1): all result and data CSVs are byte-identical to the previous release.

# Changelog (13 November 2026, evening) - output fixes, no change to any number
- Figures: all nine ggsave() calls now use bg = "white". The PNGs were previously ~90-98% transparent, so titles and axis labels disappeared on dark or coloured backgrounds (Word/PowerPoint dark mode, slides).
- run_all.py now saves everything both steps print, including R warnings, to results/run_log.txt (the README already listed this file, but nothing wrote it). Paths are passed relative to the project root, so the log no longer contains machine-specific folders (the previous log ended with a stale path from another machine).
- The log now records a warning that was not in the previous log: StructTS (UPI local linear trend, Part C backtest fit) reports "possible convergence problem: optim code 52". The fitted values and all UPI results are unchanged.
- Re-ran the full pipeline (R 4.3.3, forecast 8.21.1, vars 1.6-1, tseries 0.10-55, strucchange 1.5-3, zoo 1.8-12, ggplot2 3.4.4): all 15 data CSVs and all 34 result CSVs are byte-identical to the previous release. Figures and session_info.txt were regenerated (this run used OpenBLAS from conda-forge instead of Ubuntu's reference BLAS).
