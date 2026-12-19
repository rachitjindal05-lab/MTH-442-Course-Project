# =============================================================================
# 02_brics_analysis.R
# Currency of settlement in Russia's trade with BRICS partners, 2013 Q1 - 2021 Q4,
# plus context on domestic payment rails (UPI, Pix) and BIS currency shares.
#
# SCOPE (read this first)
#   * The primary partner-level settlement-currency series come from the Bank of Russia's
#     shares for Russia's own trade, 2013 Q1 - 2021 Q4 (36 quarters). The analysis is
#     therefore about Russia's trade with BRICS partners, not about BRICS as a whole.
#   * Nothing here is simulated or interpolated. Missing months stay missing.
#   * Scenarios extend the PRE-2022 trend. They are baselines, not forecasts of what
#     happened after 2022. A plausibility check against published post-2022 figures is
#     in Part B.
#
# Usage (from the project root):  Rscript scripts/02_brics_analysis.R data results
# Needs:  forecast, vars, tseries, strucchange, zoo, ggplot2
#   install.packages(c("forecast","vars","tseries","strucchange","zoo","ggplot2"))
# =============================================================================
# ---- packages: install any that are missing (needs internet / a CRAN mirror), then load -----------
need <- c("forecast", "vars", "tseries", "strucchange", "zoo", "ggplot2", "lmtest", "urca", "sandwich", "MASS")
miss <- need[!vapply(need, requireNamespace, logical(1), quietly = TRUE)]
if (length(miss)) {
  message("Installing missing R packages: ", paste(miss, collapse = ", "))
  if (is.null(getOption("repos")) || isTRUE(getOption("repos")[["CRAN"]] == "@CRAN@"))
    options(repos = c(CRAN = "https://cloud.r-project.org"))
  tryCatch(install.packages(miss, dependencies = TRUE), error = function(e) message(conditionMessage(e)))
  miss <- need[!vapply(need, requireNamespace, logical(1), quietly = TRUE)]
  if (length(miss)) stop("These R packages could not be installed: ", paste(miss, collapse = ", "),
                         ". Install them manually, e.g. install.packages(c(",
                         paste0('"', miss, '"', collapse = ", "), ")), and re-run.", call. = FALSE)
}
suppressPackageStartupMessages({
  library(forecast); library(vars); library(tseries)
  library(strucchange); library(zoo); library(ggplot2)
})
set.seed(2026)
# ---- folders: default to <project root>/data and /results wherever the script is launched from ------
script_dir <- tryCatch({
  a <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  if (length(a)) dirname(normalizePath(sub("^--file=", "", a[1]))) else getwd()
}, error = function(e) getwd())
proj_root <- if (basename(script_dir) == "scripts") dirname(script_dir) else getwd()
args     <- commandArgs(trailingOnly = TRUE)
data_dir <- if (length(args) >= 1) args[1] else file.path(proj_root, "data")
out_dir  <- if (length(args) >= 2) args[2] else file.path(proj_root, "results")
if (!dir.exists(data_dir)) stop("Data folder not found: ", data_dir, ". Run scripts/01_build_dataset.py first.", call. = FALSE)
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
rd  <- function(f) read.csv(file.path(data_dir, f), stringsAsFactors = FALSE)
wr  <- function(x, f) write.csv(x, file.path(out_dir, f), row.names = FALSE)
hdr <- function(x) cat("\n", strrep("=", 72), "\n", x, "\n", strrep("=", 72), "\n", sep = "")
logit <- function(p) log(p / (1 - p));  inv <- function(z) 1 / (1 + exp(-z))
ts_qdates <- function(x) { tt <- as.numeric(time(x)); y <- floor(tt + 1e-8)
                           as.Date(sprintf("%d-%02d-01", y, 3 * (round((tt - y) * 4) + 1) - 2)) }
qlab <- function(d) sprintf("%s Q%d", format(d, "%Y"), (as.integer(format(d, "%m")) - 1) %/% 3 + 1)
pal  <- c(grey = "#52514e", blue = "#2a78d6", orange = "#eb6834", green = "#1baf7a", amber = "#eda100", violet = "#6250d6")
th   <- theme_minimal(base_size = 11) +
  theme(panel.grid.minor = element_blank(), legend.position = "bottom", plot.title = element_text(face = "bold"))

# ---- provenance: R/package versions and checksums of the data files used -------------
writeLines(capture.output(sessionInfo()), file.path(out_dir, "session_info.txt"))
csvs <- list.files(data_dir, pattern = "\\.csv$", full.names = TRUE)
wr(data.frame(file = basename(csvs), md5 = unname(tools::md5sum(csvs))), "data_md5.csv")

# =============================================================================
# PART A. Bank of Russia: currency of settlement in Russia's trade with partner groups
# =============================================================================
hdr("A. Bank of Russia settlement shares (quarterly, 2013 Q1 - 2021 Q4)")
long <- rd("bank_of_russia_currency_structure_quarterly_long.csv")
GROUPS <- c(BRICS = "BRICS aggregate", CHINA = "China", INDIA = "India", EU = "EU (comparator)")
FLOWS  <- c(export_receipts = "Export receipts", import_payments = "Import payments")
get_usd <- function(flow, grp) {
  d <- long[long$flow == flow & long$group == grp & long$currency == "USD", ]
  d <- d[order(d$year, d$quarter), ]
  stopifnot(nrow(d) == 36, all(d$share_pct > 0 & d$share_pct < 100))
  ts(d$share_pct, start = c(d$year[1], d$quarter[1]), frequency = 4)
}
meta <- expand.grid(group = names(GROUPS), flow = names(FLOWS), stringsAsFactors = FALSE)
meta$key   <- paste(meta$group, meta$flow, sep = "|")
meta$label <- paste0(GROUPS[meta$group], " - ", FLOWS[meta$flow])
S <- setNames(lapply(seq_len(nrow(meta)), function(i) get_usd(meta$flow[i], meta$group[i])), meta$key)
L <- lapply(S, function(x) logit(x / 100))                     # model the logit of the USD share
n <- 36; K_B <- "BRICS|export_receipts"; K_I <- "BRICS|import_payments"

# ---- A0. Descriptives -------------------------------------------------------
desc <- do.call(rbind, lapply(seq_len(nrow(meta)), function(i) {
  x <- S[[meta$key[i]]]; d <- ts_qdates(x)
  data.frame(partner = unname(GROUPS[meta$group[i]]), flow = unname(FLOWS[meta$flow[i]]),
             first_quarter = qlab(d[1]), usd_first_pct = x[1], last_quarter = qlab(tail(d, 1)), usd_last_pct = as.numeric(tail(x, 1)),
             change_pp = round(as.numeric(tail(x, 1)) - x[1], 1), min_pct = min(x), min_quarter = qlab(d[which.min(x)]), max_pct = max(x))
}))
print(desc, row.names = FALSE); wr(desc, "A0_descriptives_usd_share.csv")

# ---- A1. Stationarity (BRICS aggregate) -------------------------------------
st <- do.call(rbind, lapply(c(K_B, K_I), function(k) {
  y <- L[[k]]; dy <- diff(y)
  data.frame(series = meta$label[meta$key == k], transform = c("level", "first difference"),
    adf_p  = c(suppressWarnings(adf.test(y)$p.value),  suppressWarnings(adf.test(dy)$p.value)),
    kpss_p = c(suppressWarnings(kpss.test(y)$p.value), suppressWarnings(kpss.test(dy)$p.value)))
}))
st[, 3:4] <- round(st[, 3:4], 3); cat("\nStationarity (logit USD share):\n"); print(st, row.names = FALSE)
wr(st, "A1_stationarity_tests.csv")

# ---- A2. Structural breaks (Bai-Perron, linear trend, up to 3 breaks, min segment 20%) -----
brk <- do.call(rbind, lapply(seq_len(nrow(meta)), function(i) {
  y <- L[[meta$key[i]]]; d <- data.frame(y = as.numeric(y), tt = seq_along(y))
  ids <- breakpoints(breakpoints(y ~ tt, data = d, h = 0.2, breaks = 3))$breakpoints
  none <- all(is.na(ids))
  data.frame(series = meta$label[i], n_breaks = if (none) 0 else length(ids),
             breaks_after = if (none) "none" else paste(qlab(ts_qdates(y)[ids]), collapse = "; "))
}))
cat("\nStructural breaks (break falls after the quarter shown):\n"); print(brk, row.names = FALSE)
wr(brk, "A2_structural_breaks.csv")

# ---- A3. Backtests: hold-out (train to 2019 Q4, 8 quarters) and rolling-origin 1-step ----------
hdr("A3. Backtests on logit(USD share); errors in percentage points of the USD share")
H_bt  <- 8
fmods <- list(
  "Random walk"         = function(x, h) rwf(x, h = h),
  "Random walk + drift" = function(x, h) rwf(x, h = h, drift = TRUE),
  "ARIMA (auto)"        = function(x, h) forecast(auto.arima(x, seasonal = FALSE), h = h),
  "ETS damped trend"    = function(x, h) forecast(ets(x, model = "AAN", damped = TRUE), h = h))
cv_rmse_pp <- function(y, f, initial = 16) {
  e  <- as.numeric(tsCV(y, function(x, h) tryCatch(f(x, h), error = function(err) rwf(x, h = h)), h = 1, initial = initial))
  o <- which(!is.na(e)); tg <- o + 1; yy <- as.numeric(y)   # tsCV row = forecast origin; target = origin + h
  sqrt(mean((100 * inv(yy[tg]) - 100 * inv(yy[tg] - e[o]))^2))
}
bt <- list(); bt_paths <- list()
for (i in seq_len(nrow(meta))) {
  k <- meta$key[i]; y <- L[[k]]; y_tr <- window(y, end = time(y)[n - H_bt]); act <- 100 * inv(tail(as.numeric(y), H_bt))
  for (m in names(fmods)) {
    f <- as.numeric(fmods[[m]](y_tr, H_bt)$mean)
    bt[[length(bt) + 1]] <- data.frame(key = k, series = meta$label[i], model = m,
      holdout_rmse_pp = sqrt(mean((100 * inv(f) - act)^2)), rolling_rmse_pp = cv_rmse_pp(y, fmods[[m]]))
    if (k %in% c(K_B, K_I)) bt_paths[[length(bt_paths) + 1]] <- data.frame(key = k, model = m,
      date = tail(ts_qdates(y), H_bt), fitted_pct = 100 * inv(f), actual_pct = act)
  }
}
bt <- do.call(rbind, bt)
rw_roll <- setNames(bt$rolling_rmse_pp[bt$model == "Random walk"], bt$key[bt$model == "Random walk"])
bt$rolling_skill_vs_rw <- round(1 - bt$rolling_rmse_pp / rw_roll[bt$key], 2)   # >0: better than random walk
bt$best_rolling <- ave(bt$rolling_rmse_pp, bt$key, FUN = function(v) v == min(v))
bt[, c("holdout_rmse_pp", "rolling_rmse_pp")] <- round(bt[, c("holdout_rmse_pp", "rolling_rmse_pp")], 2)
cat("\nBest model by rolling-origin RMSE, and its skill versus the random walk:\n")
print(bt[bt$best_rolling == 1, c("series", "model", "holdout_rmse_pp", "rolling_rmse_pp", "rolling_skill_vs_rw")], row.names = FALSE)
wr(bt[, -1], "A3_backtests_all_series.csv"); bt_paths <- do.call(rbind, bt_paths)

# ---- A4. VAR on first differences, BRICS aggregate (export and import USD shares) ------------
hdr("A4. VAR(1) on first differences of logit(USD share), BRICS aggregate")
Y  <- cbind(export = as.numeric(L[[K_B]]), import = as.numeric(L[[K_I]]))
var_fc <- function(Ytr, h, dum = NULL, dumvar = NULL) {
  dY <- diff(Ytr); colnames(dY) <- c("export", "import")
  p  <- max(1, VARselect(dY, lag.max = 3, type = "const")$selection[["SC(n)"]])
  fit <- if (is.null(dum)) VAR(dY, p = p, type = "const") else VAR(dY, p = p, type = "const", exogen = dum)
  pr  <- if (is.null(dumvar)) predict(fit, n.ahead = h) else predict(fit, n.ahead = h, dumvar = dumvar)
  d   <- sapply(c("export", "import"), function(k) pr$fcst[[k]][, "fcst"])
  list(fit = fit, p = p, levels = sweep(apply(d, 2, cumsum), 2, Ytr[nrow(Ytr), ], "+"))
}
vb <- var_fc(Y[seq_len(n - H_bt), ], H_bt)
var_bt <- c(export = sqrt(mean((100 * inv(vb$levels[, "export"]) - 100 * inv(tail(Y[, "export"], H_bt)))^2)),
            import = sqrt(mean((100 * inv(vb$levels[, "import"]) - 100 * inv(tail(Y[, "import"], H_bt)))^2)))
cat("VAR hold-out RMSE (pp): export", round(var_bt[["export"]], 2), "| import", round(var_bt[["import"]], 2), "\n")
dts_d <- ts_qdates(L[[K_B]])[-1]
dum <- matrix(0, n - 1, 2, dimnames = list(NULL, c("d2020q4", "d2021q1")))
i20 <- which(format(dts_d, "%Y-%m") == "2020-10"); dum[i20, 1] <- 1; dum[i20 + 1, 2] <- 1
H <- 40                                                                        # 2022 Q1 - 2031 Q4
vf <- var_fc(Y, H, dum = dum, dumvar = matrix(0, H, 2, dimnames = list(NULL, colnames(dum))))
cat("VAR order (SC):", vf$p, "| stable:", all(roots(vf$fit) < 1), "\n")
coefs <- do.call(rbind, lapply(c("export", "import"), function(k) {
  cf <- summary(vf$fit)$varresult[[k]]$coefficients; data.frame(equation = k, term = rownames(cf), round(cf, 4), row.names = NULL)
}))
print(coefs, row.names = FALSE); wr(coefs, "A4_var_coefficients.csv")
bg <- serial.test(vf$fit, lags.bg = 2, type = "BG")$serial
cat("Breusch-Godfrey residual autocorrelation: p =", round(bg$p.value, 3), "\n")
g1 <- causality(vf$fit, cause = "export")$Granger; g2 <- causality(vf$fit, cause = "import")$Granger
gr <- data.frame(null_hypothesis = c("export USD share does not Granger-cause import USD share",
                                     "import USD share does not Granger-cause export USD share"),
                 p_value = round(c(g1$p.value, g2$p.value), 3))
print(gr, row.names = FALSE); wr(gr, "A4_granger_tests.csv")

# ---- A5. Small-sample uncertainty: block-bootstrap drift --------------------------------------
hdr("A5. How well is the trend pinned down with 35 quarterly changes? (block bootstrap)")
OUT_Q <- as.Date(c("2020-07-01", "2020-10-01", "2021-01-01"))  # quarters of the 2020 export swing
B <- 4000; BLOCK <- 4
boot_mean <- function(d) { m <- length(d); nb <- ceiling(m / BLOCK)
  replicate(B, mean(unlist(lapply(sample.int(m - BLOCK + 1, nb, TRUE), function(s) d[s:(s + BLOCK - 1)]))[1:m])) }
boot_paths <- function(d, y_last, h) { m <- length(d); nb <- ceiling(h / BLOCK)
  t(replicate(B, y_last + cumsum(unlist(lapply(sample.int(m - BLOCK + 1, nb, TRUE), function(s) d[s:(s + BLOCK - 1)]))[1:h]))) }
adjust_d <- function(d, dts) { adj <- dts %in% OUT_Q; d[adj] <- median(d[!adj]); d }   # outlier-adjusted differences
drift <- do.call(rbind, lapply(seq_len(nrow(meta)), function(i) {
  y <- L[[meta$key[i]]]; d <- diff(as.numeric(y)); d2 <- adjust_d(d, ts_qdates(y)[-1])
  b1 <- boot_mean(d); b2 <- boot_mean(d2)
  data.frame(partner = unname(GROUPS[meta$group[i]]), flow = unname(FLOWS[meta$flow[i]]),
    drift_logit_per_year = 4 * mean(d), lo95 = 4 * quantile(b1, .025), hi95 = 4 * quantile(b1, .975),
    pp_per_year_at_50pct = 100 * mean(d), pp_lo95 = 100 * quantile(b1, .025), pp_hi95 = 100 * quantile(b1, .975),
    share_of_draws_negative = mean(b1 < 0),
    adj_drift_logit_per_year = 4 * mean(d2), adj_lo95 = 4 * quantile(b2, .025), adj_hi95 = 4 * quantile(b2, .975), row.names = NULL)
}))
drift[, sapply(drift, is.numeric)] <- round(drift[, sapply(drift, is.numeric)], 3)
print(drift[, c("partner", "flow", "drift_logit_per_year", "lo95", "hi95", "pp_per_year_at_50pct", "share_of_draws_negative")], row.names = FALSE)
wr(drift, "A5_drift_bootstrap.csv")

# ---- A6. Scenarios to 2031 Q4 (pre-2022 trend only) -----------------------------------------
hdr("A6. Scenarios to 2031 Q4: what the 2013-2021 trend implies (bootstrap, 10th-90th percentile)")
fut_dates <- seq(as.Date("2022-01-01"), by = "quarter", length.out = H)
show_h <- c(17, 20, 40)                                       # 2026 Q1, 2026 Q4, 2031 Q4
sc_sum <- list(); sc_path <- list()
for (i in seq_len(nrow(meta))) {
  y <- L[[meta$key[i]]]; d <- diff(as.numeric(y)); dts <- ts_qdates(y)[-1]
  for (v in c("all quarters", "outlier-adjusted")) {
    P <- 100 * inv(boot_paths(if (v == "all quarters") d else adjust_d(d, dts), as.numeric(tail(y, 1)), H))
    q <- apply(P, 2, quantile, c(.1, .5, .9))
    sc_sum[[length(sc_sum) + 1]] <- data.frame(group = meta$group[i], partner = unname(GROUPS[meta$group[i]]), flow = unname(FLOWS[meta$flow[i]]),
      variant = v, date = fut_dates[show_h], quarter = qlab(fut_dates[show_h]), p10 = q[1, show_h], median = q[2, show_h], p90 = q[3, show_h])
    if (v == "all quarters") sc_path[[length(sc_path) + 1]] <- data.frame(key = meta$key[i], date = fut_dates, p10 = q[1, ], median = q[2, ], p90 = q[3, ])
  }
}
sc_sum <- do.call(rbind, sc_sum); sc_path <- do.call(rbind, sc_path)
sc_out <- sc_sum; sc_out[, c("p10", "median", "p90")] <- round(sc_out[, c("p10", "median", "p90")], 1)
print(sc_out[sc_out$quarter == "2031 Q4", c("partner", "flow", "variant", "p10", "median", "p90")], row.names = FALSE)
wr(sc_out[, c("partner", "flow", "variant", "quarter", "p10", "median", "p90")], "A6_scenarios_bootstrap.csv")

# BRICS aggregate: two alternative paths for comparison (damped trend, VAR)
alt <- list(); hist <- list()
for (k in c(K_B, K_I)) {
  y <- L[[k]]; f2 <- forecast(ets(y, model = "AAN", damped = TRUE), h = H, level = 80)
  alt[[length(alt) + 1]] <- data.frame(key = k, path = "Damped trend (ETS)", date = fut_dates, value = 100 * inv(as.numeric(f2$mean)))
  alt[[length(alt) + 1]] <- data.frame(key = k, path = "VAR (differences)", date = fut_dates,
                                       value = 100 * inv(vf$levels[, if (k == K_B) "export" else "import"]))
  hist[[length(hist) + 1]] <- data.frame(key = k, date = ts_qdates(y), actual = 100 * inv(as.numeric(y)))
}
alt <- do.call(rbind, alt); hist <- do.call(rbind, hist)
alt_end <- alt[alt$date == max(alt$date), ]; alt_end$value <- round(alt_end$value, 1)
cat("\nAlternative BRICS-aggregate paths at 2031 Q4:\n"); print(alt_end, row.names = FALSE); wr(alt_end, "A6_alternative_paths_2031Q4.csv")

lab2 <- setNames(FLOWS, c(K_B, K_I)); keylab <- setNames(c("Export receipts from BRICS partners", "Import payments to BRICS partners"), c(K_B, K_I))
sp <- sc_path[sc_path$key %in% c(K_B, K_I), ]; sp$panel <- keylab[sp$key]; alt$panel <- keylab[alt$key]; hist$panel <- keylab[hist$key]
p1 <- ggplot() +
  geom_ribbon(data = sp, aes(date, ymin = p10, ymax = p90), fill = pal["orange"], alpha = .15) +
  geom_line(data = hist, aes(date, actual), colour = pal["grey"], linewidth = .9) +
  geom_line(data = sp, aes(date, median, colour = "Trend continues (bootstrap median, 10-90% band)"), linewidth = .9, linetype = 2) +
  geom_line(data = alt, aes(date, value, colour = path), linewidth = .9, linetype = 2) +
  geom_vline(xintercept = as.Date("2022-02-24"), colour = "grey55", linetype = 3) +
  facet_wrap(~panel) + coord_cartesian(ylim = c(0, 100)) +
  scale_colour_manual(values = c("Trend continues (bootstrap median, 10-90% band)" = unname(pal["orange"]),
                                 "Damped trend (ETS)" = unname(pal["green"]), "VAR (differences)" = unname(pal["violet"]))) +
  labs(title = "USD share, Russia-BRICS trade: data to 2021, trend scenarios to 2031",
       subtitle = "Solid = Bank of Russia data (ends 2021 Q4). Dashed = baselines that extend the 2013-2021 trend. Dotted line = Feb 2022.",
       x = NULL, y = "USD share, %", colour = NULL) + th + theme(legend.text = element_text(size = 8))
ggsave(file.path(out_dir, "fig1_usd_share_scenarios.png"), p1, width = 11, height = 5.4, dpi = 150, bg = "white")

# partner comparison figure
pd <- do.call(rbind, lapply(seq_len(nrow(meta)), function(i) data.frame(group = meta$group[i], partner = unname(GROUPS[meta$group[i]]),
        panel = unname(c(export_receipts = "Export receipts", import_payments = "Import payments")[meta$flow[i]]),
        date = ts_qdates(S[[meta$key[i]]]), usd = as.numeric(S[[meta$key[i]]]))))
pd$partner <- factor(pd$partner, levels = unname(GROUPS))
gcol <- setNames(unname(pal[c("blue", "orange", "green", "amber")]), unname(GROUPS))
p2 <- ggplot(pd, aes(date, usd, colour = partner, linetype = partner)) + geom_line(linewidth = .9) +
  facet_wrap(~panel) + scale_colour_manual(values = gcol) +
  scale_linetype_manual(values = c("BRICS aggregate" = "solid", "China" = "solid", "India" = "solid", "EU (comparator)" = "dashed")) +
  coord_cartesian(ylim = c(0, 100)) +
  labs(title = "USD share of settlement in Russia's trade by partner group, 2013 Q1 - 2021 Q4",
       subtitle = "The EU is a comparator, not a BRICS member. Source: Bank of Russia.", x = NULL, y = "USD share, %", colour = NULL, linetype = NULL) + th
ggsave(file.path(out_dir, "fig2_partner_comparison.png"), p2, width = 11, height = 5, dpi = 150, bg = "white")

# drift (forest) figure
dp <- drift; dp$partner <- factor(dp$partner, levels = rev(unname(GROUPS)))
p3 <- ggplot(dp, aes(pp_per_year_at_50pct, partner)) + geom_vline(xintercept = 0, colour = "grey60") +
  geom_pointrange(aes(xmin = pp_lo95, xmax = pp_hi95), colour = pal["blue"], linewidth = .7) +
  facet_wrap(~flow) +
  labs(title = "Average yearly change in USD share, 2013-2021 (95% intervals)",
       subtitle = "Percentage points per year, measured at a 50% share. Negative = moving away from the dollar.", x = "pp per year", y = NULL) + th
ggsave(file.path(out_dir, "fig3_drift_intervals.png"), p3, width = 10, height = 4.2, dpi = 150, bg = "white")

# backtest figure (BRICS aggregate)
bp <- bt_paths; bp$panel <- keylab[bp$key]
p4 <- ggplot() + geom_line(data = hist[hist$date >= as.Date("2017-01-01"), ], aes(date, actual), colour = pal["grey"], linewidth = .9) +
  geom_line(data = bp, aes(date, fitted_pct, colour = model), linewidth = .8, linetype = 2) +
  facet_wrap(~panel) + coord_cartesian(ylim = c(0, 100)) +
  scale_colour_manual(values = c("Random walk" = unname(pal["blue"]), "Random walk + drift" = unname(pal["orange"]),
                                 "ARIMA (auto)" = unname(pal["green"]), "ETS damped trend" = unname(pal["amber"]))) +
  labs(title = "Backtest: models trained to 2019 Q4, forecasting 2020 Q1 - 2021 Q4 (BRICS aggregate)", x = NULL, y = "USD share, %", colour = NULL) + th
ggsave(file.path(out_dir, "fig4_backtest.png"), p4, width = 11, height = 5, dpi = 150, bg = "white")

# =============================================================================
# PART B. Is the pre-2022 trend still plausible? Published post-2022 figures (not modelled)
# =============================================================================
hdr("B. Plausibility check against published post-2022 figures")
bench <- rd("published_benchmarks_post2022.csv"); wr(bench, "B_published_benchmarks_copy.csv")
ceil <- bench$value_pct[bench$period == "2026-02" & grepl("unfriendly", bench$measure)][1]
chk <- sc_sum[sc_sum$variant == "all quarters" & sc_sum$quarter == "2026 Q1" & sc_sum$group %in% c("BRICS", "CHINA", "INDIA"), ]
chk <- data.frame(partner = chk$partner, flow = chk$flow, scenario_median_2026Q1 = round(chk$median, 1), scenario_p10 = round(chk$p10, 1),
                  scenario_p90 = round(chk$p90, 1), published_all_partner_unfriendly_share_feb2026 = ceil)
chk$scenario_median_above_published_share <- chk$scenario_median_2026Q1 > ceil
print(chk, row.names = FALSE); wr(chk, "B_plausibility_check.csv")
cat("\nReading: USD is only part of the 'unfriendly currency' group and the published figure covers all partners,",
    "so this is a rough plausibility check, not a test.\n")

# =============================================================================
# PART C. Appendix: domestic payment rails (context only, not cross-border settlement)
# =============================================================================
hdr("C. UPI (no interpolation) and Pix (complete months only)")
upi <- rd("upi_monthly.csv"); upi$month <- as.Date(paste0(upi$month, "-01"))
y <- ts(log(upi$upi_volume_mn), start = c(2021, 6), frequency = 12)   # missing months stay NA
nu <- length(y); H_u <- 12
cat("UPI months in range:", nu, "| observed:", sum(!is.na(y)), "| missing (not imputed):", sum(is.na(y)), "\n")
um <- list(
  "Random walk + drift (end points)" = function(x, h) {
    idx <- which(!is.na(x)); i1 <- idx[1]; i2 <- tail(idx, 1); b <- (x[i2] - x[i1]) / (i2 - i1); m <- length(x); hh <- seq_len(h)
    s <- sd(diff(as.numeric(x)), na.rm = TRUE); mu <- x[i2] + b * ((m + hh) - i2); w <- 1.2816 * s * sqrt(hh + m - i2)
    list(mean = as.numeric(mu), lo = as.numeric(mu - w), hi = as.numeric(mu + w)) },
  "ARIMA(0,1,1) with drift" = function(x, h) { f <- forecast(Arima(x, order = c(0, 1, 1), include.drift = TRUE), h = h, level = 80)
    list(mean = as.numeric(f$mean), lo = as.numeric(f$lower[, 1]), hi = as.numeric(f$upper[, 1])) },
  "Local linear trend (StructTS)" = function(x, h) { f <- forecast(StructTS(x, type = "trend"), h = h, level = 80)
    list(mean = as.numeric(f$mean), lo = as.numeric(f$lower[, 1]), hi = as.numeric(f$upper[, 1])) })
tr_u <- window(y, end = time(y)[nu - H_u]); act_u <- exp(tail(as.numeric(y), H_u)); stopifnot(!anyNA(act_u))
ubt <- do.call(rbind, lapply(names(um), function(m) data.frame(model = m,
          mape_pct = round(100 * mean(abs(exp(um[[m]](tr_u, H_u)$mean) - act_u) / act_u), 2))))
cat("Backtest (train to Sep 2025, forecast Oct 2025 - Sep 2026):\n"); print(ubt, row.names = FALSE); wr(ubt, "C_upi_backtest_mape.csv")
best_u <- ubt$model[which.min(ubt$mape_pct)]; cat("Best model on the backtest:", best_u, "\n")
# Forecast only as far as the backtest validates (12 months). A 5-year extrapolation depends on the model,
# so the spread across models is reported as a sensitivity instead of a forecast.
fu <- um[[best_u]](y, H_u)
upi_fc <- data.frame(month = seq(max(upi$month), by = "month", length.out = H_u + 1)[-1], model = best_u,
                     volume_mn = round(exp(fu$mean)), lo80 = round(exp(fu$lo)), hi80 = round(exp(fu$hi)))
wr(upi_fc, "C_upi_forecast_next12m.csv")
cat(sprintf("UPI Sep 2026: %.1f bn; forecast Sep 2027: %.1f bn (80%% band %.1f - %.1f)\n", tail(upi$upi_volume_mn, 1) / 1000,
            tail(upi_fc$volume_mn, 1) / 1000, tail(upi_fc$lo80, 1) / 1000, tail(upi_fc$hi80, 1) / 1000))
sens <- do.call(rbind, lapply(names(um), function(m) { f <- um[[m]](y, 60)
  data.frame(model = m, holdout_mape_pct = ubt$mape_pct[ubt$model == m], sep2027_bn = round(exp(f$mean[12]) / 1000, 1),
             sep2031_bn = round(exp(f$mean[60]) / 1000, 1)) }))
cat("\nHorizon sensitivity (billion transactions per month):\n"); print(sens, row.names = FALSE); wr(sens, "C_upi_horizon_sensitivity.csv")
cat(sprintf("UPI year-on-year, Sep 2026 vs Sep 2025: %.1f%%\n", 100 * (upi$upi_volume_mn[nu] / upi$upi_volume_mn[nu - 12] - 1)))
p5 <- ggplot() +
  geom_ribbon(data = upi_fc, aes(month, ymin = lo80 / 1000, ymax = hi80 / 1000), fill = pal["orange"], alpha = .15) +
  geom_line(data = upi_fc, aes(month, volume_mn / 1000), colour = pal["orange"], linewidth = .9, linetype = 2) +
  geom_line(data = upi, aes(month, upi_volume_mn / 1000), colour = pal["grey"], linewidth = .9) +
  geom_point(data = upi[!is.na(upi$upi_volume_mn), ], aes(month, upi_volume_mn / 1000), colour = pal["grey"], size = .9) +
  labs(title = "UPI monthly transactions: history and 12-month forecast (context only)",
       subtitle = paste0("Model: ", best_u, ". Gaps are the eight months missing from the upload; they are not filled. Band = 80%."),
       x = NULL, y = "Billion transactions per month") + th
ggsave(file.path(out_dir, "fig5_upi_forecast.png"), p5, width = 10, height = 4.8, dpi = 150, bg = "white")

pix <- rd("pix_monthly.csv"); pix_ok <- pix[pix$pix_status == "ok", ]
cat("Pix months in file:", nrow(pix), "| complete and used:", nrow(pix_ok), "\n")
upi$m <- format(upi$month, "%Y-%m")
cmp <- do.call(rbind, lapply(pix_ok$month[pix_ok$month >= "2025-10"], function(mm) {
  prev <- format(seq(as.Date(paste0(mm, "-01")), by = "-1 year", length.out = 2)[2], "%Y-%m")
  data.frame(month = mm,
    pix_value_yoy_pct = round(100 * (pix_ok$pix_value_total[pix_ok$month == mm] / pix_ok$pix_value_total[pix_ok$month == prev] - 1), 1),
    upi_value_yoy_pct = round(100 * (upi$upi_value_cr[upi$m == mm] / upi$upi_value_cr[upi$m == prev] - 1), 1))
}))
print(cmp, row.names = FALSE); wr(cmp, "C_pix_upi_yoy.csv")
cat(sprintf("Mean YoY growth: Pix value %.1f%% (%d months), UPI value %.1f%% (%d months)\n",
            mean(cmp$pix_value_yoy_pct, na.rm = TRUE), sum(!is.na(cmp$pix_value_yoy_pct)),
            mean(cmp$upi_value_yoy_pct, na.rm = TRUE), sum(!is.na(cmp$upi_value_yoy_pct))))
# unit cross-check against Banco Central totals quoted in the press (see DATA_DICTIONARY.md)
yr25 <- sum(pix_ok$pix_value_total[pix_ok$month >= "2025-01" & pix_ok$month <= "2025-10"])
cat(sprintf("Unit check: sum of Pix Jan-Oct 2025 = %.0f (file units); press reports about R$ 28 trillion, so the unit is R$ billion.\n", yr25))
p6 <- ggplot(pix_ok, aes(as.Date(paste0(month, "-01")), pix_value_total)) +
  geom_line(colour = pal["green"], linewidth = .9) + geom_point(colour = pal["green"], size = 1.8) +
  labs(title = "Pix total monthly value, complete months only (R$ billion)", x = NULL, y = "R$ billion") + th
ggsave(file.path(out_dir, "fig6_pix_value.png"), p6, width = 9, height = 4.2, dpi = 150, bg = "white")

# =============================================================================
# PART D. BIS Triennial Survey: share of global FX turnover by currency (descriptive)
# =============================================================================
hdr("D. BIS triennial FX turnover shares (% of a 200% total)")
bis <- rd("bis_otc_fx_turnover_by_currency_triennial.csv")
bs <- bis[bis$currency %in% c("CNY", "INR", "BRL", "RUB", "ZAR") & bis$year %in% c(2010, 2022), ]
bw <- reshape(bs[, c("currency", "year", "share_of_200pct_total")], idvar = "currency", timevar = "year", direction = "wide")
names(bw) <- c("currency", "share_2010", "share_2022"); bw$change_pp <- round(bw$share_2022 - bw$share_2010, 1)
bis25 <- rd("bis_2025_survey_shares.csv")
bw$share_2025 <- bis25$share_april2025_of_200pct_total[match(bw$currency, bis25$currency)]
print(bw, row.names = FALSE); wr(bw, "D_bis_shares_2010_2022_2025.csv")
bs <- rbind(bs[, c("currency", "year", "share_of_200pct_total")],
            data.frame(currency = bw$currency, year = 2025, share_of_200pct_total = bw$share_2025))
bs$year <- factor(bs$year)
p7 <- ggplot(bs, aes(reorder(currency, -share_of_200pct_total), share_of_200pct_total, fill = year)) +
  geom_col(position = position_dodge(width = .8), width = .75) +
  scale_fill_manual(values = c("2010" = unname(pal["blue"]), "2022" = unname(pal["orange"]), "2025" = unname(pal["violet"]))) +
  labs(title = "Share of global OTC FX turnover by currency (BIS surveys)",
       subtitle = "2025: CNY as published by BIS; INR, BRL, ZAR, RUB computed from the BIS annex (approximate).",
       x = NULL, y = "% of total (sums to 200%)", fill = NULL) + th
ggsave(file.path(out_dir, "fig7_bis_shares.png"), p7, width = 9, height = 4.4, dpi = 150, bg = "white")

# =============================================================================
# PART E. Multi-horizon validation, residual diagnostics, anomaly audit, and currency decomposition
# =============================================================================

# ---- A7. Multi-horizon, multi-origin validation (h = 1, 4, 8 quarters; early vs late origins) ----
hdr("A7. Rolling-origin validation at h = 1, 4, 8; errors in percentage points of the USD share")
cv_rows <- list()
for (i in seq_len(nrow(meta))) {
  y <- L[[meta$key[i]]]; yy <- as.numeric(y)
  for (m in names(fmods)) {
    fm <- function(x, h) tryCatch(fmods[[m]](x, h), error = function(err) rwf(x, h = h))
    E <- tsCV(y, fm, h = 8, initial = 16)
    for (h in c(1, 4, 8)) {
      org <- which(!is.na(E[, h])); tgt <- org + h          # tsCV row = forecast origin; target = origin + h
      err <- 100 * (inv(yy[tgt]) - inv(yy[tgt] - E[org, h]))
      rm <- function(v) if (length(v)) sqrt(mean(v^2)) else NA_real_
      cv_rows[[length(cv_rows) + 1]] <- data.frame(key = meta$key[i], series = meta$label[i], model = m, horizon_q = h,
        n_origins = length(tgt), rmse_pp = rm(err), rmse_early_origins_pp = rm(err[org <= 24]), n_early = sum(org <= 24),
        rmse_late_origins_pp = rm(err[org >= 25]), n_late = sum(org >= 25))
    }
  }
}
cv <- do.call(rbind, cv_rows)
rw_h <- cv[cv$model == "Random walk", c("key", "horizon_q", "rmse_pp")]; names(rw_h)[3] <- "rw_rmse"
cv <- merge(cv, rw_h, by = c("key", "horizon_q")); cv$skill_vs_rw <- 1 - cv$rmse_pp / cv$rw_rmse
cv <- cv[order(cv$series, cv$horizon_q, cv$model), ]
num <- sapply(cv, is.numeric); cv[num] <- lapply(cv[num], round, 2)
wr(cv[, setdiff(names(cv), c("key", "rw_rmse"))], "A7_multi_origin_backtests.csv")
bestcv <- do.call(rbind, lapply(split(cv, list(cv$key, cv$horizon_q)), function(d) d[which.min(d$rmse_pp), ]))
bestcv <- bestcv[order(bestcv$series, bestcv$horizon_q), c("series", "horizon_q", "model", "rmse_pp", "n_origins", "skill_vs_rw")]
cat("Best model per series and horizon (skill = 1 - RMSE / RMSE of the random walk; 0 = no better):\n"); print(bestcv, row.names = FALSE)
wr(bestcv, "A7_best_by_horizon.csv")
cat(sprintf("Share of series x horizon cells where the best model beats the random walk by more than 10%%: %.0f%% (%d of %d)\n",
            100 * mean(bestcv$skill_vs_rw > 0.10), sum(bestcv$skill_vs_rw > 0.10), nrow(bestcv)))

# ---- A8. Model diagnostics ----------------------------------------------------------------------
hdr("A8. Residual diagnostics (logit USD share)")
dg <- do.call(rbind, lapply(seq_len(nrow(meta)), function(i) {
  y <- L[[meta$key[i]]]; a <- auto.arima(y, seasonal = FALSE); r <- as.numeric(residuals(a))
  e <- ets(y, model = "AAN", damped = TRUE); re <- as.numeric(residuals(e))
  df <- sum(arimaorder(a)[c(1, 3)])
  data.frame(series = meta$label[i], arima_order = paste0("(", paste(arimaorder(a), collapse = ","), ")"),
    arima_ljungbox_p = Box.test(r, lag = 8, type = "Ljung-Box", fitdf = df)$p.value, arima_shapiro_p = shapiro.test(r)$p.value,
    ets_ljungbox_p = Box.test(re, lag = 8, type = "Ljung-Box", fitdf = 2)$p.value, ets_shapiro_p = shapiro.test(re)$p.value)
}))
dg[, -(1:2)] <- round(dg[, -(1:2)], 3); print(dg, row.names = FALSE); wr(dg, "A8_residual_diagnostics.csv")
nt <- normality.test(vf$fit, multivariate.only = TRUE)$jb.mul$JB
cat("VAR(1) residuals: multivariate Jarque-Bera p =", round(nt$p.value, 3), "| Breusch-Godfrey p =", round(bg$p.value, 3), "\n")
wr(data.frame(test = c("VAR stability (all roots < 1)", "Breusch-Godfrey autocorrelation p", "Jarque-Bera normality p"),
              result = c(all(roots(vf$fit) < 1), round(bg$p.value, 3), round(nt$p.value, 3))), "A8_var_diagnostics.csv")

# ---- A9. Audit of the 2020 Q4 observation --------------------------------------------------------
hdr("A9. Audit of the 2020 Q4 export observation (Bank of Russia file, vintage 7 April 2022)")
ql <- long[long$flow == "export_receipts" & long$group %in% c("ALL", "BRICS", "CHINA", "INDIA", "EU") &
           long$currency %in% c("USD", "EUR", "RUB") , ]
ql$qd <- as.Date(sprintf("%d-%02d-01", ql$year, 3 * ql$quarter - 2))
aud <- do.call(rbind, lapply(split(ql, list(ql$group, ql$currency)), function(d) {
  d <- d[order(d$qd), ]; dd <- diff(d$share_pct); z <- (dd - median(dd)) / (1.4826 * mad(dd, constant = 1))
  g <- function(yr, q) d$share_pct[d$year == yr & d$quarter == q]
  data.frame(group = d$group[1], currency = d$currency[1], q2_2020 = g(2020, 2), q3_2020 = g(2020, 3), q4_2020 = g(2020, 4), q1_2021 = g(2021, 1),
             change_into_q4_pp = round(g(2020, 4) - g(2020, 3), 1), robust_z_of_change = round(z[which(d$year[-1] == 2020 & d$quarter[-1] == 4)], 1))
}))
aud <- aud[order(aud$currency, aud$group), ]; print(aud, row.names = FALSE); wr(aud, "A9_anomaly_audit.csv")
sums <- aggregate(share_pct ~ flow + group + year + quarter, data = long, FUN = sum)
cnt  <- aggregate(share_pct ~ flow + group + year + quarter, data = long, FUN = length)
full <- sums[cnt$share_pct == 4, ]
cat(sprintf("Internal consistency: %d complete group-quarters; largest deviation of the four currency shares from 100 = %.2f pp\n",
            nrow(full), max(abs(full$share_pct - 100))))
ad <- drift[drift$flow == "Export receipts", c("partner", "drift_logit_per_year", "lo95", "hi95", "adj_drift_logit_per_year", "adj_lo95", "adj_hi95")]
cat("\nEffect of the 2020 swing on the export drift (all quarters vs the three swing quarters replaced by the median change):\n"); print(ad, row.names = FALSE)
wr(ad, "A9_drift_with_and_without_2020_swing.csv")

# ---- B2. Bilateral trade values (published totals, 2022 onward; not modelled) ---------------------
hdr("B2. Published bilateral trade totals (post-2022)")
bi <- rd("bilateral_trade_published.csv"); ch <- bi[bi$pair == "China-Russia", ]
ch$growth_pct <- c(NA, round(100 * (ch$value[-1] / ch$value[-nrow(ch)] - 1), 1))
print(ch[, c("pair", "period", "value", "growth_pct")], row.names = FALSE)
cat("(Growth is computed from the rounded totals, so it can differ by 0.1 pp from the rates the press reports.)\n")
wr(bi[, c("pair", "period", "value", "measure", "source", "extracted")], "B2_bilateral_trade_copy.csv")
p8 <- ggplot(ch, aes(period, value)) + geom_col(fill = pal["blue"], width = .6) +
  geom_text(aes(label = value), vjust = -.4, size = 3.3, colour = pal["grey"]) +
  labs(title = "China-Russia two-way goods trade, USD billion",
       subtitle = "Chinese customs totals as reported by the press. They do not say which currency was used.", x = NULL, y = "USD billion") +
  coord_cartesian(ylim = c(0, 275)) + th
ggsave(file.path(out_dir, "fig8_china_russia_trade.png"), p8, width = 8, height = 4.2, dpi = 150, bg = "white")

# ---- C2. UPI: can the eight missing months be recovered, and does it matter? --------------------
hdr("C2. UPI missing months recovered from press reports of NPCI data (validation and sensitivity)")
pr <- rd("upi_recovered_from_press.csv"); idx <- (as.integer(substr(pr$month, 1, 4)) - 2021) * 12 + as.integer(substr(pr$month, 6, 7)) - 5
yu <- ts(log(upi$upi_volume_mn), start = c(2021, 6), frequency = 12)   # series from Part C (gaps = NA)
stopifnot(all(is.na(yu[idx])))
sm <- as.numeric(tsSmooth(StructTS(yu, type = "trend")))[idx]
chk2 <- data.frame(month = pr$month, press_volume_mn = pr$upi_volume_mn, model_implied_mn = round(exp(sm)),
                   difference_pct = round(100 * (pr$upi_volume_mn / exp(sm) - 1), 1),
                   avg_ticket_inr = round(pr$upi_value_cr * 1e7 / (pr$upi_volume_mn * 1e6)))
obs_ticket <- upi$upi_value_cr * 1e7 / (upi$upi_volume_mn * 1e6)
print(chk2, row.names = FALSE); wr(chk2, "C2_upi_press_recovery_check.csv")
cat(sprintf("Average ticket (INR per transaction) in the NPCI files: %.0f - %.0f; in the recovered months: %.0f - %.0f\n",
            min(obs_ticket, na.rm = TRUE), max(obs_ticket, na.rm = TRUE), min(chk2$avg_ticket_inr), max(chk2$avg_ticket_inr)))
yf <- yu; yf[idx] <- log(pr$upi_volume_mn)
tr_f <- window(yf, end = time(yf)[nu - H_u])
gf <- do.call(rbind, lapply(names(um), function(m) data.frame(model = m,
        holdout_mape_gap_pct = ubt$mape_pct[ubt$model == m],
        holdout_mape_filled_pct = round(100 * mean(abs(exp(um[[m]](tr_f, H_u)$mean) - act_u) / act_u), 2),
        sep2027_gap_bn = round(exp(um[[m]](yu, H_u)$mean[H_u]) / 1000, 1),
        sep2027_filled_bn = round(exp(um[[m]](yf, H_u)$mean[H_u]) / 1000, 1))))
print(gf, row.names = FALSE); wr(gf, "C2_upi_gap_vs_filled.csv")
cat("The main analysis keeps the gaps; the press-recovered values are used only in this check.\n")

# ---- E1. Which currencies replaced the USD? Change in each currency's share, 2013 Q1 -> 2021 Q4 ------------
hdr("E1. Change in each currency's share of settlement, 2013 Q1 to 2021 Q4 (pp)")
dec <- do.call(rbind, lapply(c("BRICS", "CHINA", "INDIA"), function(g) do.call(rbind, lapply(names(FLOWS), function(f) {
  d <- long[long$group == g & long$flow == f, ]
  a <- d[d$year == 2013 & d$quarter == 1, ]; b <- d[d$year == 2021 & d$quarter == 4, ]
  data.frame(group = g, flow = f, currency = a$currency, share_2013Q1 = a$share_pct,
             share_2021Q4 = b$share_pct[match(a$currency, b$currency)], row.names = NULL)
}))))
dec$change_pp <- round(dec$share_2021Q4 - dec$share_2013Q1, 1)
print(dec, row.names = FALSE); wr(dec, "E1_currency_decomposition_2013Q1_2021Q4.csv")


# ---- A7b. Selection check: choose the model on EARLY origins, judge it on LATE origins -------------
hdr("A7b. Honest check of model selection (select on origins up to 2018 Q4, evaluate on later origins)")
cvr <- cv[!is.na(cv$rmse_early_origins_pp) & !is.na(cv$rmse_late_origins_pp), ]
sel <- do.call(rbind, lapply(split(cvr, list(cvr$key, cvr$horizon_q), drop = TRUE), function(d) {
  b <- d[which.min(d$rmse_early_origins_pp), ]; rw <- d[d$model == "Random walk", ]
  data.frame(series = b$series, horizon_q = b$horizon_q, selected_on_early_origins = b$model, n_early = b$n_early, n_late = b$n_late,
             late_rmse_selected_pp = b$rmse_late_origins_pp, late_rmse_random_walk_pp = rw$rmse_late_origins_pp,
             late_skill_vs_rw = round(1 - b$rmse_late_origins_pp / rw$rmse_late_origins_pp, 2), row.names = NULL) }))
sel <- sel[order(sel$series, sel$horizon_q), ]; print(sel, row.names = FALSE); wr(sel, "A7b_selection_check.csv")
cat(sprintf("Cells where the early-selected model beats the random walk by more than 10%% on later origins: %d of %d\n",
            sum(sel$late_skill_vs_rw > 0.10), nrow(sel)))

# =============================================================================
# PART F. IMF invoicing-currency panel (Boz et al. 2025, IMF WP/2025/178; version of 29 August 2025)
# =============================================================================
hdr("F. IMF Global Trade Invoicing Currency Patterns Database")
imf <- rd("imf_invoicing_panel.csv")
vars_imf <- c("export_usd", "export_eur", "export_cny", "export_home", "import_usd", "import_eur", "import_cny", "import_home")
has <- rowSums(!is.na(imf[, vars_imf])) > 0
cat("Country codes:", length(unique(imf$iso3)), "| country-years in sheet:", nrow(imf), "| with any value:", sum(has),
    "| years:", min(imf$year), "-", max(imf$year), "\n")
cov <- do.call(rbind, lapply(c("RUS", "CHN", "IND", "BRA", "ZAF"), function(c) {
  d <- imf[imf$iso3 == c, ]
  if (!nrow(d)) return(data.frame(iso3 = c, variable = "all", n_years = 0, first_year = NA, last_year = NA))
  do.call(rbind, lapply(vars_imf, function(v) { y <- d$year[!is.na(d[[v]])]
    data.frame(iso3 = c, variable = v, n_years = length(y), first_year = if (length(y)) min(y) else NA, last_year = if (length(y)) max(y) else NA) })) }))
print(cov[cov$variable %in% c("all", "export_usd", "export_cny", "export_home", "import_usd", "import_cny"), ], row.names = FALSE)
wr(cov, "F1_imf_coverage_brics.csv")
absent <- setdiff(c("CHN", "IRN", "EGY", "ARE", "ETH"), unique(imf$iso3)); cat("BRICS-related codes absent from the panel:", paste(absent, collapse = ", "), "\n")

# F2. Russia in the IMF panel versus our Bank of Russia all-partner series (annual means of quarters)
ru <- imf[imf$iso3 == "RUS", ]
annual_bor <- function(flow, cur) { d <- long[long$flow == flow & long$group == "ALL" & long$currency == cur, ]
  tapply(d$share_pct, d$year, mean) }
cmp2 <- do.call(rbind, lapply(list(c("export_receipts", "USD", "export_usd"), c("export_receipts", "EUR", "export_eur"), c("export_receipts", "RUB", "export_home"),
                                    c("import_payments", "USD", "import_usd"), c("import_payments", "EUR", "import_eur"), c("import_payments", "RUB", "import_home")), function(z) {
  a <- annual_bor(z[1], z[2]); yrs <- 2013:2021; b <- ru[[z[3]]][match(yrs, ru$year)]
  data.frame(flow = z[1], currency = z[2], imf_variable = z[3], years = "2013-2021", max_abs_difference_pp = round(max(abs(a[as.character(yrs)] - b)), 2),
             mean_abs_difference_pp = round(mean(abs(a[as.character(yrs)] - b)), 2)) }))
cat("\nIMF Russia entries vs Bank of Russia all-partner annual means (pp):\n"); print(cmp2, row.names = FALSE); wr(cmp2, "F2_imf_vs_bank_of_russia_russia.csv")

# F3. Russia, all partners: what the pre-2022 trend implied for 2022-2023, against what the IMF panel reports
all_s <- list(export_receipts = logit(get_usd("export_receipts", "ALL") / 100), import_payments = logit(get_usd("import_payments", "ALL") / 100))
f3 <- do.call(rbind, lapply(names(all_s), function(fl) {
  y <- all_s[[fl]]; d <- diff(as.numeric(y)); P <- 100 * inv(boot_paths(d, as.numeric(tail(y, 1)), 8))
  ann <- function(M, i) rowMeans(M[, i, drop = FALSE]); e <- 100 * inv(as.numeric(forecast(ets(y, model = "AAN", damped = TRUE), h = 8)$mean))
  act <- ru[[ if (fl == "export_receipts") "export_usd" else "import_usd" ]]
  do.call(rbind, lapply(1:2, function(k) { i <- (4 * (k - 1) + 1):(4 * k); q <- quantile(ann(P, i), c(.1, .5, .9))
    a <- act[ru$year == 2021 + k]
    data.frame(flow = fl, year = 2021 + k, imf_actual_usd_pct = a, trend_p10 = q[[1]], trend_median = q[[2]], trend_p90 = q[[3]],
               ets_damped = mean(e[i]), actual_below_p10 = a < q[[1]], row.names = NULL) })) }))
f3[, sapply(f3, is.numeric)] <- round(f3[, sapply(f3, is.numeric)], 1)
cat("\nUSD share, all Russian partners: pre-2022 trend scenarios vs IMF-reported actual (annual):\n"); print(f3, row.names = FALSE)
wr(f3, "F3_trend_vs_actual_russia_all_partners.csv")

# F4. Which currencies replaced the USD in Russia's trade, all partners (IMF panel; rouble = home currency)
f4 <- do.call(rbind, lapply(c(2013, 2021, 2022, 2023), function(yr) { r <- ru[ru$year == yr, ]
  data.frame(year = yr, flow = c("Exports", "Imports"), USD = c(r$export_usd, r$import_usd), EUR = c(r$export_eur, r$import_eur),
             CNY = c(r$export_cny, r$import_cny), rouble = c(r$export_home, r$import_home)) }))
f4$unclassified <- round(100 - rowSums(f4[, c("USD", "EUR", "CNY", "rouble")], na.rm = TRUE), 1)
print(f4, row.names = FALSE); wr(f4, "F4_russia_currency_mix_imf.csv")

# F5. The other BRICS economies in the panel
f5 <- do.call(rbind, lapply(c("BRA", "IND", "ZAF", "RUS"), function(c) { d <- imf[imf$iso3 == c, ]
  do.call(rbind, lapply(c("export", "import"), function(fl) { u <- d[[paste0(fl, "_usd")]]; ok <- which(!is.na(u))
    h <- d[[paste0(fl, "_home")]]
    if (!length(ok)) return(NULL)
    pick <- function(yr) { j <- which(d$year == yr); c(usd = if (length(j)) u[j] else NA_real_, home = if (length(j)) h[j] else NA_real_) }
    data.frame(iso3 = c, flow = fl, first_year = d$year[min(ok)], last_year = d$year[max(ok)],
               usd_first = round(u[min(ok)], 1), usd_2013 = round(pick(2013)[["usd"]], 1), usd_2021 = round(pick(2021)[["usd"]], 1),
               usd_last = round(u[max(ok)], 1), home_2013 = round(pick(2013)[["home"]], 1), home_last = if (any(!is.na(h))) round(tail(na.omit(h), 1), 1) else NA_real_) })) }))
print(f5, row.names = FALSE); wr(f5, "F5_other_brics_imf.csv")


# F6. Predictive-failure test at 2022 (annual, Russia all partners, IMF panel,
# logit USD share on a linear trend). Fit the model ONLY on pre-2022 years;
# test the 2022-2023 forecasts with the Chow predictive-failure statistic F = ((RSS_all - RSS_pre)/n2)/(RSS_pre/(n1-2)) ~ F(n2, n1-2). Indicative small-sample test.
chow <- do.call(rbind, lapply(c("export_usd", "import_usd"), function(v) {
  d <- ru[!is.na(ru[[v]]) & ru$year <= 2023, ];
  d$z <- logit(d[[v]] / 100)
  pre <- d[d$year <= 2021, ]; post <- d[d$year >= 2022, ]
  n1 <- nrow(pre); n2 <- nrow(post)
  fit_pre <- lm(z ~ year, data = pre)
  rss_pre <- sum(resid(fit_pre)^2)
  fit_all <- lm(z ~ year, data = d)
  Fst <- ((sum(resid(fit_all)^2) - rss_pre) / n2) / (rss_pre / (n1 - 2))
  data.frame(series = v, pre_2022_years = paste(min(pre$year), max(pre$year), sep = "-"),
             n_pre = n1, n_post = n2, F = round(Fst, 2),
             p_value = signif(pf(Fst, n2, n1 - 2, lower.tail = FALSE), 3))
}))
cat("\nPredictive-failure test, break at 2022 (indicative: 14 pre-break years, 2 post-break years; serially correlated errors may affect inference):\n")
print(chow, row.names = FALSE)
wr(chow, "F6_chow_predictive_failure_2022.csv")

# figure: Russia, all partners, IMF panel
rp <- do.call(rbind, lapply(c("export", "import"), function(fl) do.call(rbind, lapply(c("usd", "eur", "cny", "home"), function(v) {
  x <- ru[[paste0(fl, "_", v)]]; data.frame(year = ru$year, share = x, currency = c(usd = "USD", eur = "EUR", cny = "CNY (yuan)", home = "Rouble")[[v]],
    panel = ifelse(fl == "export", "Export receipts", "Import payments")) }))))
rp <- rp[!is.na(rp$share), ]; rp$currency <- factor(rp$currency, levels = c("USD", "EUR", "CNY (yuan)", "Rouble"))
p9 <- ggplot(rp, aes(year, share, colour = currency)) + geom_line(linewidth = .9) + geom_point(size = 1.2) +
  geom_vline(xintercept = 2021.5, colour = "grey55", linetype = 3) + facet_wrap(~panel) +
  scale_colour_manual(values = c(USD = unname(pal["blue"]), EUR = unname(pal["amber"]), "CNY (yuan)" = unname(pal["orange"]), Rouble = unname(pal["green"]))) +
  labs(title = "Currency of invoicing or settlement in Russia's trade, all partners, 2008-2023",
       subtitle = "IMF panel (Boz et al. 2025). Russian entries are settlement shares. Dotted line separates 2021 from 2022.", x = NULL, y = "% of trade", colour = NULL) + th
ggsave(file.path(out_dir, "fig9_russia_imf_currency_mix.png"), p9, width = 11, height = 4.8, dpi = 150, bg = "white")

# ---- Guard: the DISPLAY_ONLY monthly panel repeats quarterly values and must not be used as monthly data ------
# Note: nothing in this script reads the DISPLAY_ONLY monthly panel; settlement models use the quarterly Bank of Russia data only.

cat("\nDone. Tables and figures written to:", out_dir, "\n")
