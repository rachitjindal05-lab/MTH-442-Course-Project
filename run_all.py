#!/usr/bin/env python3
"""Runs the whole pipeline from anywhere:  python run_all.py
Step 1 rebuilds data/ from raw/ (scripts/01_build_dataset.py); step 2 runs the R analysis into results/.
Everything printed by both steps (including R warnings) is also saved to results/run_log.txt."""
import os, shutil, subprocess, sys
root = os.path.dirname(os.path.abspath(__file__))
rscript = shutil.which("Rscript")
if not rscript:
    sys.exit("Rscript not found. Install R (>= 4.3) from https://cran.r-project.org and make sure Rscript is on your PATH.")
results = os.path.join(root, "results")
os.makedirs(results, exist_ok=True)
# paths are given relative to the project root (each step runs there), so the log holds no machine-specific folders
steps = [[sys.executable, "-I", os.path.join(root, "scripts", "01_build_dataset.py"), "raw", "data"],
         [rscript, os.path.join(root, "scripts", "02_brics_analysis.R"), "data", "results"]]
with open(os.path.join(results, "run_log.txt"), "w", encoding="utf-8") as log:
    for cmd in steps:
        # stream each step's output to the screen and to the log as it runs
        p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                             encoding="utf-8", errors="replace", cwd=root)
        for line in p.stdout:
            sys.stdout.write(line); log.write(line)
        if p.wait() != 0:
            sys.exit(f"Step failed (exit code {p.returncode}): {os.path.basename(cmd[1] if cmd[1] != '-I' else cmd[2])}. See results/run_log.txt.")
print("\nFinished. See the results/ folder (console output saved in results/run_log.txt).")
