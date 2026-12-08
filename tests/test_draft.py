#!/usr/bin/env python3
"""Offline checks for the SPPP lab kit draft.

Run from anywhere:
    python3 tests/test_draft.py

Optional: point KIT_DIR at the downloaded vendor files to verify the lock hashes:
    KIT_DIR=/tmp/opencode/kit python3 tests/test_draft.py
"""
import csv
import hashlib
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FAILS = []
PASSES = []


def check(cond, msg):
    if cond:
        PASSES.append(msg)
    else:
        FAILS.append(msg)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


lock_path = ROOT / "config" / "lab-kit.lock.json"
lock = json.loads(lock_path.read_text(encoding="utf-8"))
check(lock.get("schemaVersion") == 1, "lock schemaVersion is 1")
files = lock.get("files", [])
check(len(files) >= 4, f"lock lists {len(files)} files")
check(any(f.get("id") == "abb-agent" and f.get("manual") for f in files),
      "ABB agent is marked manual")

for f in files:
    fid = f.get("id", "?")
    if f.get("manual"):
        check(not f.get("url"), f"{fid}: manual entry has no download URL")
        check(f.get("optional") is True, f"{fid}: manual entry is optional")
        continue
    check(bool(re.fullmatch(r"[0-9a-f]{64}", f.get("sha256", ""))), f"{fid}: SHA-256 is 64 hex chars")
    check(f.get("size", 0) > 0, f"{fid}: size is positive")
    check(f.get("url", "").startswith("https://"), f"{fid}: URL is HTTPS")
    check(f.get("maxBytes", 0) > f.get("size", 0), f"{fid}: maxBytes is above size")
    check(bool(f.get("requiredFor")), f"{fid}: requiredFor is set")

# Layout the labs depend on.
build = ROOT / "lab-build"
for rel in [
    "install-webstack.ps1",
    "labapp/index.php",
    "labapp/config.php",
    "labapp/data/orders.csv",
    "dkr/compose.yaml",
]:
    check((build / rel).is_file(), f"layout: {rel} exists")

svgs = list((build / "labapp" / "uploads" / "2026").glob("*.svg"))
check(len(svgs) == 6, f"layout: 6 SVG uploads (found {len(svgs)})")

installer = (build / "install-webstack.ps1").read_text(encoding="utf-8")
check("C:\\lab\\installers" in installer, "install-webstack.ps1 still expects C:\\lab\\installers")
check("C:\\lab\\build" in installer, "install-webstack.ps1 still expects C:\\lab\\build")
check("httpd-2.4*.zip" in installer and "php-8.3*.zip" in installer,
      "install-webstack.ps1 globs the Apache and PHP zips")

# The trainer fault script must not be in the kit.
leaks = list(build.rglob("trainer-faults.ps1"))
check(not leaks, "no trainer-faults.ps1 under lab-build")

# Synthetic data only.
with open(build / "labapp" / "data" / "orders.csv", newline="", encoding="utf-8") as fh:
    rows = list(csv.DictReader(fh))
check(len(rows) == 200, f"lab app data has 200 rows (found {len(rows)})")
customers = {r.get("customer", "") for r in rows}
check(all(any(word in c for word in ("Sample", "Demo", "Example")) for c in customers),
      "all lab app customers are synthetic labels")

# No lab addresses, no obvious credentials.
text_files = [p for p in ROOT.rglob("*")
              if p.is_file() and p.suffix.lower() in {".md", ".ps1", ".json", ".php", ".yaml", ".yml", ".csv", ".txt"}]
forbidden = [
    (r"\b10\.120\.\d+\.\d+\b", "old lab subnet"),
    (r"\b10\.0\.0\.210\b", "DSM address"),
    (r"\b(password|passwd)\s*[:=]\s*['\"][^'\"]+['\"]", "hardcoded password"),
    (r"\bDBPassword\s*=", "Zabbix DB password"),
    (r"\b(api[_-]?key|bot[_-]?token|smbpass)\b", "credential field"),
]
for pattern, label in forbidden:
    hits = []
    for p in text_files:
        for i, line in enumerate(p.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            if re.search(pattern, line, re.IGNORECASE):
                hits.append(f"{p.relative_to(ROOT)}:{i}: {line.strip()[:100]}")
    check(not hits, f"no {label} in text files" + ("" if not hits else f" -> {hits[:3]}"))

# Readme links resolve.
readme = (ROOT / "README.md").read_text(encoding="utf-8")
for target in re.findall(r"\]\(([^)]+)\)", readme):
    if target.startswith("http") or target.startswith("#"):
        continue
    check((ROOT / target).exists(), f"README link resolves: {target}")

# Student quick start is pinned to the setup default and checks the hash.
setup_text = (ROOT / "setup.ps1").read_text(encoding="utf-8")
repo_match = re.search(r"\$Repo\s*=\s*'([^']+)'", setup_text)
ref_match = re.search(r"\$Ref\s*=\s*'([^']+)'", setup_text)
check(repo_match is not None, "setup.ps1 declares a default Repo")
check(ref_match is not None, "setup.ps1 declares a default Ref")
quick = (ROOT / "docs" / "STUDENT-QUICKSTART.md").read_text(encoding="utf-8")
check(repo_match is not None and repo_match.group(1) in quick,
      "quick start names the setup default repo")
if ref_match is not None:
    check(re.search(rf"\$Tag\s*=\s*'{re.escape(ref_match.group(1))}'", quick) is not None,
          "quick start pins the setup default tag")
else:
    check(False, "quick start pins the setup default tag")
check("releases/download/$Tag" in quick, "quick start builds the release URL from $Tag")
check("Get-FileHash" in quick and "SHA256" in quick, "quick start verifies SHA-256")
check("-Ref $Tag" in quick, "quick start passes the pinned tag to setup")
check("Invoke-Expression" not in quick and "iex " not in quick.lower(),
      "quick start does not execute downloaded text")
check("ABB" in quick and "Manual" in quick, "quick start documents manual ABB")
check("-ZipPath" in quick and "-Sha256" in quick,
      "quick start documents the high-assurance ZIP pin")
check("handout" in quick.lower(), "quick start names the offline handout")

# The reviewed bootstrap pin must match the script and every printed copy.
pin_path = ROOT / "config" / "bootstrap.sha256"
check(pin_path.is_file(), "config/bootstrap.sha256 exists")
bootstrap_pin = pin_path.read_text(encoding="utf-8").split()[0].lower() if pin_path.is_file() else ""
check(re.fullmatch(r"[0-9a-f]{64}", bootstrap_pin) is not None,
      "bootstrap pin is 64 hex chars")
check(bootstrap_pin == sha256(ROOT / "setup.ps1"),
      "bootstrap pin matches setup.ps1")
check(f"$SetupSha256 = '{bootstrap_pin}'" in quick,
      "quick start uses the reviewed bootstrap pin")
check(f"$SetupSha256 = '{bootstrap_pin}'" in readme,
      "README uses the reviewed bootstrap pin")
layout = (ROOT / "docs" / "LAYOUT-AND-LABS.md").read_text(encoding="utf-8")
check(f"$SetupSha256 = '{bootstrap_pin}'" in layout,
      "layout doc uses the reviewed bootstrap pin")
check("BOOTSTRAP-TRUST.md" in readme, "README links the bootstrap trust procedure")
check(repo_match is not None and repo_match.group(1) in readme,
      "README names the intended repo")
check("STUDENT-QUICKSTART.md" in readme, "README links the student quick start")

# Optional: verify the downloaded vendor files against the lock.
kit_dir = os.environ.get("KIT_DIR")
if kit_dir:
    for f in files:
        if f.get("manual"):
            continue
        name = f.get("filename")
        path = Path(kit_dir) / name
        check(path.is_file(), f"KIT_DIR: {name} exists")
        if path.is_file():
            check(path.stat().st_size == f["size"], f"KIT_DIR: {name} size matches")
            check(sha256(path) == f["sha256"], f"KIT_DIR: {name} SHA-256 matches")

print(f"PASS {len(PASSES)}")
for p in PASSES:
    print(f"  ok  {p}")
if FAILS:
    print(f"FAIL {len(FAILS)}")
    for f in FAILS:
        print(f"  !!  {f}")
    sys.exit(1)
print("All draft checks passed.")
