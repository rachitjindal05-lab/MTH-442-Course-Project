#!/usr/bin/env python3
"""
01_build_dataset.py  -  builds the clean CSVs in data/ from the original files in raw/.

Usage (from the project root):   python3 scripts/01_build_dataset.py raw data
Needs: Python 3.9+, openpyxl, and the `pdftotext` command (poppler-utils).

Manually maintained inputs (NOT rebuilt here; listed with checksums in data/manual_inputs_manifest.csv):
  published_benchmarks_post2022.csv, bilateral_trade_published.csv, upi_recovered_from_press.csv, bis_2025_survey_shares.csv

Rules followed:
  * Nothing is simulated, interpolated or imputed. A month that is not in the raw files is
    written as an empty cell with status MISSING_IN_UPLOAD.
  * Observations that are incomplete are kept in the file, flagged, and logged in
    data/excluded_observations.csv. The R script does not use them.
"""
import csv, glob, hashlib, os, re, subprocess, sys, datetime as dt
import openpyxl

# Default folders are resolved relative to the project root (the parent of scripts/), so the script
# works no matter which directory it is launched from. Explicit arguments are used as given.
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "raw")
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "data")
os.makedirs(OUT, exist_ok=True)
MON = {m: i for i, m in enumerate(["January", "February", "March", "April", "May", "June", "July",
                                   "August", "September", "October", "November", "December"], 1)}
excluded = []   # (series, period, reason)


def pdf_text(path):
    """Text of a PDF via poppler's pdftotext (-layout). Returns None, with a warning, if pdftotext is unavailable."""
    try:
        return subprocess.run(["pdftotext", "-layout", path, "-"], capture_output=True, check=True,
                              encoding="utf-8", errors="replace").stdout
    except FileNotFoundError:
        print(f"WARNING: 'pdftotext' not found (install poppler-utils / poppler); cannot re-read {os.path.basename(path)}.")
    except subprocess.CalledProcessError as e:
        print(f"WARNING: pdftotext failed on {os.path.basename(path)}: {e.stderr}")
    return None


def write(name, rows, fields=None):
    fields = fields or list(rows[0])
    with open(os.path.join(OUT, name), "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=fields)
        w.writeheader(); w.writerows(rows)


def months(a, b):
    y, m = a; out = []
    while (y, m) <= b:
        out.append(f"{y}-{m:02d}"); y, m = (y + (m == 12), m % 12 + 1)
    return out


# ---------------------------------------------------------------- 0. input manifest
man = []
for f in sorted(os.listdir(RAW)):
    p = os.path.join(RAW, f)
    if f.startswith((".", "~$")) or not os.path.isfile(p):   # skip OS/Office junk (.DS_Store, ~$lock files)
        continue
    man.append(dict(file=f, bytes=os.path.getsize(p), sha256=hashlib.sha256(open(p, "rb").read()).hexdigest()))
write("input_manifest.csv", man)

# ---------------------------------------------------------------- 1. UPI (NPCI)
raw_upi = {}
for f in sorted(glob.glob(os.path.join(RAW, "Product-Statistics-UPI*.xlsx"))):
    ws = openpyxl.load_workbook(f, data_only=True).active
    for r in list(ws.iter_rows(values_only=True))[1:]:
        if not r[0]:
            continue
        m, y = r[0].split("-")
        key = f"{int(y)}-{MON[m]:02d}"
        raw_upi[key] = dict(vol=float(r[1]), avg_daily_vol=float(r[2]), val_cr=float(r[3]), file=os.path.basename(f))
# a month that covers only part of a calendar month is excluded (days covered = volume / avg daily volume)
for k, v in list(raw_upi.items()):
    days = v["vol"] / v["avg_daily_vol"]
    y, m = int(k[:4]), int(k[5:])
    dim = ((dt.date(y + (m == 12), m % 12 + 1, 1)) - dt.date(y, m, 1)).days
    if days < dim - 0.5:
        excluded.append(("UPI", k, f"partial month: file covers about {days:.0f} of {dim} days"))
        del raw_upi[k]
first, last = min(raw_upi), max(raw_upi)
upi_rows = []
for k in months((int(first[:4]), int(first[5:])), (int(last[:4]), int(last[5:]))):
    r = raw_upi.get(k)
    if r is None:
        excluded.append(("UPI", k, "month absent from the uploaded NPCI workbooks; not imputed"))
    upi_rows.append(dict(
        month=k,
        upi_volume_mn=r["vol"] if r else "",
        upi_value_cr=r["val_cr"] if r else "",
        upi_avg_daily_volume_mn=r["avg_daily_vol"] if r else "",
        upi_value_bn_inr=round(r["val_cr"] * 0.01, 2) if r else "",
        upi_status="ok" if r else "MISSING_IN_UPLOAD"))
write("upi_monthly.csv", upi_rows)

# ---------------------------------------------------------------- 2. Pix (Banco Central do Brasil)
pix_rows = []
with open(os.path.join(RAW, "valor-das-transaes-pix.csv"), encoding="utf-8-sig") as fh:
    for r in csv.DictReader(fh):
        k = r["DateTime"][:7]
        ok = r["Valor Fora do SPI"].strip() != "" and r["Valor SPI"].strip() != ""
        if not ok:
            excluded.append(("Pix", k, "'Valor Fora do SPI' is blank, so 'Total' equals the SPI part only; excluded"))
        pix_rows.append(dict(month=k, pix_value_outside_spi=r["Valor Fora do SPI"], pix_value_spi=r["Valor SPI"],
                             pix_value_total=r["Total"] if ok else "", pix_status="ok" if ok else "excluded_incomplete"))
write("pix_monthly.csv", pix_rows)

# ---------------------------------------------------------------- 3. Bank of Russia currency structure
ws = openpyxl.load_workbook(os.path.join(RAW, "cur_str.xlsx"), data_only=True).active
grid = list(ws.iter_rows(values_only=True))
CUR = {"в российских рублях": "RUB", "в долларах США": "USD", "в евро": "EUR", "в иных валютах": "OTHER"}
GRP = {"Поступления, всего": "ALL", "Перечисления, всего": "ALL", "Страны дальнего зарубежья": "FAR_ABROAD",
       "Страны ЕС": "EU", "Страны БРИКС": "BRICS", "КИТАЙ": "CHINA", "ИНДИЯ": "INDIA", "ТУРЦИЯ": "TURKEY",
       "Страны СНГ": "CIS", "Страны ЕАЭС": "EAEU", "БЕЛАРУСЬ": "BELARUS", "КАЗАХСТАН": "KAZAKHSTAN",
       "АРМЕНИЯ*": "ARMENIA", "КИРГИЗИЯ**": "KYRGYZSTAN"}
ROM = {"I": 1, "II": 2, "III": 3, "IV": 4}
long_rows, flow, hdr, grp = [], None, None, None
for i, r in enumerate(grid):
    lab = r[0].strip() if isinstance(r[0], str) else r[0]
    if any(isinstance(c, str) and "квартал" in c for c in r[1:]):
        hdr = r                                      # most recent header row
    if lab == "Поступления, всего":
        flow = "export_receipts"                     # Поступления = receipts for exports
    elif lab == "Перечисления, всего":
        flow = "import_payments"                     # Перечисления = payments for imports
    if lab in GRP:
        grp = GRP[lab]; continue
    if lab in CUR and flow and hdr and grp:
        for j, c in enumerate(hdr[1:], 1):
            v = r[j]
            m = re.match(r"(I|II|III|IV) квартал (\d{4})", str(c))
            if not m or v is None or isinstance(v, str):    # skip annual columns and '-' (not reported)
                continue
            long_rows.append(dict(flow=flow, group=grp, currency=CUR[lab], year=int(m.group(2)),
                                  quarter=ROM[m.group(1)], share_pct=float(v)))
write("bank_of_russia_currency_structure_quarterly_long.csv", long_rows)

wide = {}
for r in long_rows:
    if r["group"] != "BRICS":
        continue
    k = (r["year"], r["quarter"]); wide.setdefault(k, dict(year=k[0], quarter=k[1]))
    wide[k][f"{'export' if r['flow'] == 'export_receipts' else 'import'}_{r['currency'].lower()}_pct"] = r["share_pct"]
cols = ["year", "quarter"] + [f"{f}_{c}_pct" for f in ("export", "import") for c in ("rub", "usd", "eur", "other")]
write("bank_of_russia_brics_settlement_quarterly.csv", [wide[k] for k in sorted(wide)], cols)

# ---------------------------------------------------------------- 4. BIS Triennial Survey, Table 4
txt = pdf_text(os.path.join(RAW, "202210-commentary-otc-derivatives.pdf"))
want = ["USD", "EUR", "CNY", "INR", "BRL", "RUB", "ZAR"]; bis = []
tab = txt[txt.index("OTC foreign exchange turnover by currency"):] if txt else ""
for line in tab.splitlines():
    p = line.split()
    if p and p[0] in want and len(p) >= 11 and all(re.fullmatch(r"[\d,.]+|\.\.\.", x) for x in p[1:11]):
        for i, yr in enumerate([2010, 2013, 2016, 2019, 2022]):
            bis.append(dict(currency=p[0], year=yr, avg_daily_turnover_usd_bn=p[1 + 2 * i].replace(",", ""),
                            share_of_200pct_total=p[2 + 2 * i]))
        want.remove(p[0])
if txt is None:
    print("  -> keeping the existing data/bis_otc_fx_turnover_by_currency_triennial.csv unchanged")
else:
    assert not want, f"BIS rows not found: {want}"
    write("bis_otc_fx_turnover_by_currency_triennial.csv", bis)

# ---------------------------------------------------------------- 5. Bank of Russia official rates (one day)
t = pdf_text(os.path.join(RAW, "cbr_eng_currency_base_daily.pdf"))
snap = {}
for line in (t or "").splitlines():
    m = re.match(r"\s*(\d{3})\s+([A-Z]{3})\s+(\d+)\s+.+?\s+([\d.]+)\s*$", line)
    if m:
        snap[m.group(2)] = (int(m.group(3)), float(m.group(4)))
if t is None:
    print("  -> keeping the existing data/cbr_official_rates_2026-10-10.csv unchanged")
else:
    rr = [dict(date="2026-10-10", currency=c, unit=snap[c][0], rub_per_unit_listed=snap[c][1],
               rub_per_1_unit=round(snap[c][1] / snap[c][0], 6)) for c in ["USD", "EUR", "INR", "CNY", "BRL", "ZAR", "AED", "IRR"]]
    write("cbr_official_rates_2026-10-10.csv", rr)

# ---------------------------------------------------------------- 6. merged monthly panel (convenience view only)
upid = {r["month"]: r for r in upi_rows}; pixd = {r["month"]: r for r in pix_rows}
panel = []
for k in months((2013, 1), (2026, 9)):
    y, m = int(k[:4]), int(k[5:]); b = wide.get((y, (m - 1) // 3 + 1))
    row = dict(month=k)
    row.update({c: (b[c] if b else "") for c in cols[2:]})
    row["bor_quarterly_value_repeated_over_3_months"] = 1 if b else ""
    u = upid.get(k); row["upi_volume_mn"] = u["upi_volume_mn"] if u else ""; row["upi_value_cr"] = u["upi_value_cr"] if u else ""
    p = pixd.get(k); row["pix_value_total_brl_bn"] = p["pix_value_total"] if p else ""
    panel.append(row)
write("brics_monthly_panel_DISPLAY_ONLY_quarterly_values_repeated.csv", panel)   # NOT for modelling: quarterly shares repeated over 3 months


# ---------------------------------------------------------------- 7. IMF invoicing-currency panel (Boz et al. 2025, WP/2025/178)
imf_f = [f for f in os.listdir(RAW) if f.startswith("Boz et al. (2025)") and f.endswith(".xlsx")]
if imf_f:
    ws = openpyxl.load_workbook(os.path.join(RAW, imf_f[0]), data_only=True)["ICPD 2.0"]
    g = list(ws.iter_rows(values_only=True))
    names = ["year", "export_usd", "export_eur", "export_cny", "export_home", "import_usd", "import_eur", "import_cny", "import_home", "imfcode", "iso3"]
    assert [str(c) for c in g[0]] == ["year", "ExportUSD_20", "ExportEUR_20", "ExportCNY_20", "ExportHome_20", "ImportUSD_20", "ImportEUR_20", "ImportCNY_20", "ImportHome_20", "imfcode", "ISO3C"], g[0]
    out = [dict(zip(["iso3", "imfcode", "year"] + names[1:9], [r[10], r[9], r[0]] + ["" if v is None else v for v in r[1:9]])) for r in g[1:]]
    write("imf_invoicing_panel.csv", out)

# ---------------------------------------------------------------- 8. manifest of the manually maintained inputs
MANUAL = ["published_benchmarks_post2022.csv", "bilateral_trade_published.csv", "upi_recovered_from_press.csv", "bis_2025_survey_shares.csv"]
mm = []
for f in MANUAL:
    pth = os.path.join(OUT, f)
    if not os.path.exists(pth):
        sys.exit(f"manually maintained input missing: {f}")
    rws = list(csv.DictReader(open(pth, encoding="utf-8")))
    urls = sorted({u.strip() for r in rws for k in ("url", "source_url") for u in (r.get(k) or "").split(";") if u.strip()})
    mm.append(dict(file=f, rows=len(rws), sha256=hashlib.sha256(open(pth, "rb").read()).hexdigest(),
                   source_urls=" ; ".join(urls), read_on=" ; ".join(sorted({r.get("extracted", "") for r in rws}))))
write("manual_inputs_manifest.csv", mm)

write("excluded_observations.csv", [dict(series=a, period=b, reason=c) for a, b, c in excluded])
print(f"built {len(os.listdir(OUT))} files in {OUT}; excluded observations: {len(excluded)}")
