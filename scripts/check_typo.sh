#!/usr/bin/env bash
# spike111: typo tolerance probe.
# Criteria (typo-probe-plan-2026-12-21):
#   (1) default OFF: switch unchecked, typing nihap adds zero
#       typo: diag lines;
#   (2) ON: nihap (adjacent key) / xieixe (transposition;
#       zhogn retired run14 - native fuzzy already covers the
#       zhong family, appended suppressed; laohsi fallback) /
#       niho (missing letter) each produce a typo: probe line
#       with appended>=1 and rawPreserved=1, shots for candidate
#       adjudication (appended after native, top unchanged);
#   (3) exact nihao: zero new typo: lines (never probes);
#   (4) password field: zero new typo: lines;
#   (5) privacy: typo: diag carries no input/candidate text;
#       sentinel version line; switch restored OFF at the end.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK typo (spike111 typo tolerance probe) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.120 (20270209)}"
log "expected version: $EXPECT_VERSION"
VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT fuzzy: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400 ;; esac
CX=$((SW / 2))
STATUS_FILE="/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"

shot_log() {
  local bytes sha
  bytes=$(wc -c <"$EV/$1.png" 2>/dev/null || echo 0)
  sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "TYPO_SHOT $1.png bytes=$bytes sha256=$sha"
}

diag_count() {
  local n
  n=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -cF "$1" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}

dump_typo_diag() { # $1 label: status fuzzy: lines for adjudication
  log "TYPO_DIAG_DUMP begin ($1)"
  adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "typo:" | tail -40 | \
    while IFS= read -r line; do log "TYPO_DIAG $line"; done
  log "TYPO_DIAG_DUMP end ($1)"
}

wait_diag_count_gt() { # $1 fixed string $2 baseline $3 timeout $4 label
  local waited=0
  log "diag wait ($4): $1 baseline=$2 timeout=${3}s"
  while [ "$waited" -lt "$3" ]; do
    if [ "$(diag_count "$1")" -gt "$2" ]; then
      log "diag proven ($4): $1"; return 0
    fi
    sleep 5; waited=$((waited + 5))
  done
  log "diag NOT proven ($4): $1 after ${3}s count=$(diag_count "$1")"
  dump_typo_diag "$4"
  return 1
}

wait_kb() {
  local i fr h
  for i in $(seq 1 15); do
    fr=$(ime_frame_now); h=$(frame_height "$fr")
    if [ "${h:-0}" -ge 600 ] 2>/dev/null; then
      log "keyboard ready ($1): frame=[$fr] h=$h"; return 0
    fi
    sleep 2
  done
  log "keyboard NOT ready ($1): frame=[${fr:-none}]"; return 1
}

letter_pm() {
  case "$1" in
    q) echo "50 211" ;;  w) echo "150 211" ;; e) echo "250 211" ;;
    r) echo "350 211" ;; t) echo "450 211" ;; y) echo "550 211" ;;
    u) echo "650 211" ;; i) echo "750 211" ;; o) echo "850 211" ;;
    p) echo "950 211" ;;
    a) echo "100 398" ;; s) echo "200 398" ;; d) echo "300 398" ;;
    f) echo "400 398" ;; g) echo "500 398" ;; h) echo "600 398" ;;
    j) echo "700 398" ;; k) echo "800 398" ;; l) echo "900 398" ;;
    z) echo "200 585" ;; x) echo "300 585" ;; c) echo "400 585" ;;
    v) echo "500 585" ;; b) echo "600 585" ;; n) echo "700 585" ;;
    m) echo "800 585" ;;
    *) return 1 ;;
  esac
}

type_pinyin() { # $1 = letters
  local i ch pm xy
  for i in $(seq 1 ${#1}); do
    ch=$(printf '%s' "$1" | cut -c"$i")
    pm=$(letter_pm "$ch") || continue
    xy=$(bench_pt "$SW" "$SH" $pm)
    tap_xy $xy
    sleep 0.3
  done
  sleep 2
}

open_host_page() { # $1 = input type $2 = label
  local url="data:text/html,<meta name=viewport content=\"width=device-width\"><h1>TYPO%48OST</h1><input type=$1 placeholder=TYPO%5FINPUT autofocus style=\"display:block;font-size:40px;width:92%;height:250px\">"
  adb shell "am start -a android.intent.action.VIEW -d '$url' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1
  sleep 4
  local i t
  for i in 1 2 3; do
    dump_ui "typo_host_$2_$i"
    for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
      if find_tap "$EV/typo_host_$2_$i.xml" "$t"; then sleep 2; break; fi
    done
    if $UI find-text "$EV/typo_host_$2_$i.xml" "TYPO" >/dev/null 2>&1; then
      log "host page marker seen ($2 pass $i)"; break
    fi
    sleep 2
  done
  tap_xy "$CX" $((SH / 4)); sleep 2
}

# The typo switch sits after the fuzzy group rows on the Virtual
# keyboard subpage; checked state is read from the row's Switch node.
TYPO_RE='Typo tolerance|打错容错|打錯容錯'

switch_checked() { # $1 dump basename $2 title substring (en)
  # run14: the row sat half-exposed at the screen bottom, its own
  # Switch was absent from the dump, and the ancestor climb read
  # the PREVIOUS row's switch (r/l, default off) - checked=false
  # while the probe proved the pref was on. Read the Switch whose
  # bounds center-y is nearest the title's, and only within one
  # row height; otherwise unknown (caller centers the row first).
  python3 - "$EV/$1.xml" "$2" <<'PY' 2>/dev/null || echo unknown
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception:
    print("unknown"); raise SystemExit
needle = sys.argv[2]
def center_y(n):
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds") or "")
    return (int(m.group(2)) + int(m.group(4))) // 2 if m else None
title_y = None
for n in root.iter():
    if needle in (n.get("text") or ""):
        title_y = center_y(n)
        break
if title_y is None:
    print("unknown"); raise SystemExit
best = None
for n in root.iter():
    if (n.get("class") or "").endswith(("Switch", "CheckBox")):
        y = center_y(n)
        if y is None:
            continue
        d = abs(y - title_y)
        if best is None or d < best[0]:
            best = (d, n.get("checked") or "unknown")
print(best[1] if best and best[0] <= 160 else "unknown")
PY
}

row_center_y() { # $1 dump basename $2 title substring -> center y or -1
  python3 - "$EV/$1.xml" "$2" <<'PY' 2>/dev/null || echo -1
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception:
    print(-1); raise SystemExit
for n in root.iter():
    if sys.argv[2] in (n.get("text") or ""):
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds") or "")
        print((int(m.group(2)) + int(m.group(4))) // 2 if m else -1)
        raise SystemExit
print(-1)
PY
}

center_typo_row() { # $1 dump basename $2 needle $3 label
  # Scroll just enough to bring the switch row into the middle
  # band [SH/4, 3SH/4] before reading checked or tapping, so the
  # row's own Switch node is composed in the dump (run14 on=0).
  local base="$1" needle="$2" label="$3" c cy delta
  for c in 1 2 3 4 5 6; do
    cy=$(row_center_y "$base" "$needle")
    case "$cy" in ''|*[!0-9-]*) cy=-1 ;; esac
    if [ "$cy" -lt 0 ]; then
      log "typo row center ($label pass $c): title not in dump"
      return 1
    fi
    if [ "$cy" -ge $((SH / 4)) ] && [ "$cy" -le $((SH * 3 / 4)) ]; then
      log "typo row centered ($label pass $c): cy=$cy band=[$((SH / 4)),$((SH * 3 / 4))]"
      return 0
    fi
    delta=$((cy - SH / 2))
    log "typo row center ($label pass $c): cy=$cy delta=$delta - small swipe"
    if [ "$delta" -gt 0 ]; then
      adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH * 3 / 4 - delta)) 400 >/dev/null 2>&1
    else
      adb shell input swipe "$CX" $((SH / 4)) "$CX" $((SH / 4 - delta)) 400 >/dev/null 2>&1
    fi
    sleep 1
    dump_ui "$base"
  done
  log "typo row center ($label): still outside band after 6 swipes cy=$(row_center_y "$base" "$needle")"
  return 1
}

FS_CHECKED_AFTER="unknown"
set_typo_switch() { # $1 title regex $2 en substring $3 true/false $4 label
  local re="$1" needle="$2" want="$3" label="$4"
  local i marker dir="up" top_passes=0 prev_hash="" hash checked
  FS_CHECKED_AFTER="unknown"
  adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  local vk_open=0 backs=0
  for i in $(seq 1 40); do
    dump_ui "typo_vk_nav_${label}_$i"
    if $UI find-text "$EV/typo_vk_nav_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      vk_open=1; log "typo switch row visible ($label nav pass $i)"; break
    fi
    if find_tap "$EV/typo_vk_nav_${label}_$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
      vk_open=1; log "virtual keyboard page opened ($label nav pass $i)"; sleep 2; break
    fi
    marker="$(settings_subpage_marker "$EV/typo_vk_nav_${label}_$i.xml")"
    if [ -n "$marker" ] && [ "$marker" != "virtual-keyboard" ] && [ "$backs" -lt 4 ]; then
      backs=$((backs + 1))
      log "typo nav ($label pass $i): subpage marker=$marker - Back to root ($backs/4)"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2; continue
    fi
    hash="$(sha256sum "$EV/typo_vk_nav_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ "$dir" = "up" ] && { [ "$top_passes" -ge 12 ] || { [ "$top_passes" -ge 1 ] && [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; }; }; then
      dir="down"; log "typo nav ($label): settings top reached - searching downward"
    fi
    prev_hash="$hash"
    if [ "$dir" = "up" ]; then
      top_passes=$((top_passes + 1)); scroll_settings_toward_top "$CX" "$SH"
    else
      scroll_settings_toward_bottom "$CX" "$SH"
    fi
  done
  if [ "$vk_open" != "1" ]; then
    log "virtual keyboard page NOT opened ($label)"; return 1
  fi
  for i in $(seq 1 30); do
    dump_ui "typo_vk_row_${label}_$i"
    if $UI find-text "$EV/typo_vk_row_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      center_typo_row "typo_vk_row_${label}_$i" "$needle" "$label" || true
      if ! $UI find-text "$EV/typo_vk_row_${label}_$i.xml" "$re" >/dev/null 2>&1; then
        log "typo switch row lost while centering ($label pass $i) - keep searching"
        continue
      fi
      checked=$(switch_checked "typo_vk_row_${label}_$i" "$needle")
      log "typo switch row found ($label pass $i) checked=$checked want=$want"
      snap "typo_switch_${label}_before"; shot_log "typo_switch_${label}_before"
      if [ "$checked" = "$want" ]; then
        FS_CHECKED_AFTER="$checked"
        log "typo switch already $want ($label) - not tapping"
        return 0
      fi
      if find_tap "$EV/typo_vk_row_${label}_$i.xml" "$re"; then
        sleep 2
        local r
        for r in 1 2 3; do
          dump_ui "typo_switch_${label}_after"
          center_typo_row "typo_switch_${label}_after" "$needle" "${label}_after" || true
          FS_CHECKED_AFTER=$(switch_checked "typo_switch_${label}_after" "$needle")
          log "typo switch after tap ($label readback $r) checked=$FS_CHECKED_AFTER want=$want"
          [ "$FS_CHECKED_AFTER" = "$want" ] && break
          sleep 1
        done
        snap "typo_switch_${label}_after"; shot_log "typo_switch_${label}_after"
        return 0
      fi
      log "typo switch row tap failed ($label pass $i)"; return 1
    fi
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  log "typo switch row NOT found on virtual keyboard page ($label)"
  return 1
}


# ---------- helpers ----------
clear_comp() {
  local i
  for i in 1 2 3 4 5 6 7 8 9 10; do adb shell input keyevent KEYCODE_DEL >/dev/null 2>&1; sleep 0.2; done
  sleep 1
}

probe_appended_count() { # lines typo: probe ... appended>=1 rawPreserved=1
  local n
  n=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -Ec "typo: probe variants=[0-9]+ appended=[1-9][0-9]* .*rawPreserved=1" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}

wait_appended_gt() { # $1 baseline $2 label
  local waited=0
  while [ "$waited" -lt 30 ]; do
    if [ "$(probe_appended_count)" -gt "$1" ]; then
      log "typo appended proven ($2): count=$(probe_appended_count) baseline=$1"
      return 0
    fi
    sleep 3; waited=$((waited + 3))
  done
  log "typo appended NOT proven ($2) after 30s count=$(probe_appended_count)"
  dump_typo_diag "$2"
  return 1
}

# ---------- phase 1: default OFF, zero trigger ----------
KB_OK=0; DEFAULT_OFF_OK=0
TYPO_BEFORE=$(diag_count "typo:")
open_host_page text typo_off
if wait_kb typo_off; then
  KB_OK=1
  type_pinyin "nihap"
  snap typo_default_off; shot_log typo_default_off
  TYPO_AFTER=$(diag_count "typo:")
  log "default-off typo diag before=$TYPO_BEFORE after=$TYPO_AFTER"
  [ "$TYPO_AFTER" = "$TYPO_BEFORE" ] && DEFAULT_OFF_OK=1
  clear_comp
fi

# ---------- phase 2: switch ON, three slip kinds ----------
ON_OK=0; ADJ_OK=0; TRANS_OK=0; MISS_OK=0
if set_typo_switch "$TYPO_RE" "Typo tolerance" true typo_on; then
  [ "$FS_CHECKED_AFTER" = "true" ] && ON_OK=1
fi
open_host_page text typo_on
if wait_kb typo_on; then
  BASE=$(probe_appended_count)
  type_pinyin "nihap"
  if wait_appended_gt "$BASE" adjacent; then ADJ_OK=1; fi
  snap typo_nihap; shot_log typo_nihap
  clear_comp
  # Transposition: xieixe -> xiexie. zhogn retired (run14:
  # native fuzzy covers zhong family, appended suppressed=5).
  # xieixe/laohsi are invalid segmentations whose transposed
  # variant ranks first in TypoTolerance.variants (simulated
  # against the syllable table); laohsi is the fallback if the
  # native engine happens to cover xieixe too.
  BASE=$(probe_appended_count)
  type_pinyin "xieixe"
  if wait_appended_gt "$BASE" transposition; then TRANS_OK=1; fi
  snap typo_xieixe; shot_log typo_xieixe
  clear_comp
  if [ "$TRANS_OK" != "1" ]; then
    BASE=$(probe_appended_count)
    type_pinyin "laohsi"
    if wait_appended_gt "$BASE" transposition_fallback; then TRANS_OK=1; fi
    snap typo_laohsi; shot_log typo_laohsi
    clear_comp
  fi
  BASE=$(probe_appended_count)
  type_pinyin "niho"
  if wait_appended_gt "$BASE" missing; then MISS_OK=1; fi
  snap typo_niho; shot_log typo_niho
  clear_comp
fi

# ---------- phase 3: exact input never probes ----------
EXACT_OK=0
TYPO_BEFORE=$(diag_count "typo: probe")
open_host_page text typo_exact
if wait_kb typo_exact; then
  type_pinyin "nihao"
  snap typo_exact; shot_log typo_exact
  TYPO_AFTER=$(diag_count "typo: probe")
  log "exact typo probe diag before=$TYPO_BEFORE after=$TYPO_AFTER"
  [ "$TYPO_AFTER" = "$TYPO_BEFORE" ] && EXACT_OK=1
  clear_comp
fi

# ---------- phase 4: password zero-trigger + privacy + restore ----------
PW_OK=0
TYPO_BEFORE=$(diag_count "typo:")
open_host_page password typo_pw
if wait_kb typo_pw; then
  type_pinyin "nihap"
  snap typo_password; shot_log typo_password
  TYPO_AFTER=$(diag_count "typo:")
  log "password typo diag before=$TYPO_BEFORE after=$TYPO_AFTER"
  [ "$TYPO_AFTER" = "$TYPO_BEFORE" ] && PW_OK=1
fi
RESTORE_OK=0
if set_typo_switch "$TYPO_RE" "Typo tolerance" false typo_restore; then
  [ "$FS_CHECKED_AFTER" = "false" ] && RESTORE_OK=1
fi
PRIVACY_OK=1
TYPO_LINES=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "typo:" || true)
for needle in nihap xieixe laohsi nihao niho; do
  case "$TYPO_LINES" in *"$needle"*) PRIVACY_OK=0; log "privacy leak in typo diag: $needle" ;; esac
done
SENTINEL_OK=0
[ "$(diag_count "logging enabled version=$EXPECT_VERSION")" -ge 1 ] && SENTINEL_OK=1

dump_typo_diag final
log "TYPO_FLAGS sentinel=$SENTINEL_OK kb=$KB_OK default_off=$DEFAULT_OFF_OK on=$ON_OK adjacent=$ADJ_OK transposition=$TRANS_OK missing=$MISS_OK exact=$EXACT_OK pw_zero=$PW_OK restore=$RESTORE_OK privacy=$PRIVACY_OK"
VERDICT_DONE=1
if [ "$SENTINEL_OK" = "1" ] && [ "$KB_OK" = "1" ] && [ "$DEFAULT_OFF_OK" = "1" ] && \
   [ "$ON_OK" = "1" ] && [ "$ADJ_OK" = "1" ] && [ "$TRANS_OK" = "1" ] && \
   [ "$MISS_OK" = "1" ] && [ "$EXACT_OK" = "1" ] && [ "$PW_OK" = "1" ] && \
   [ "$RESTORE_OK" = "1" ] && [ "$PRIVACY_OK" = "1" ]; then
  log "VERDICT typo: PASS (default off zero, adjacent/transposition/missing appended>=1 rawPreserved, exact zero, password zero, privacy; shots for appended-candidate adjudication)"
else
  log "VERDICT typo: FAIL (sentinel=$SENTINEL_OK kb=$KB_OK default_off=$DEFAULT_OFF_OK on=$ON_OK adjacent=$ADJ_OK transposition=$TRANS_OK missing=$MISS_OK exact=$EXACT_OK pw_zero=$PW_OK restore=$RESTORE_OK privacy=$PRIVACY_OK - see TYPO_FLAGS and shots)"
fi
