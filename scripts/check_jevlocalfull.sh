#!/usr/bin/env bash
# Opt-in full segment: default jevlocal criteria plus the
# full 986 MB shard download/assembly/whole-file sha/install
# and route=LOCAL true generation (phase 7 in
# check_jevlocal.sh). Separate check name so the default
# jevlocal regression never pulls 986 MB; dispatch with
# checks=ocr,jevlocalfull (ocr first warms PP-OCR).
# run_checks gives this check 1800s.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JEVLOCAL_FULL=1 exec bash "$ROOT/scripts/check_jevlocal.sh"
