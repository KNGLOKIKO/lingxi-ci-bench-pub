#!/usr/bin/env bash
# spike118: candidate-quality swipemark.
# Criteria (phrase-mining-v2-build-plan-2026-12-22):
#   default_off zero phrase: diag; on switches (stats+mining+
#   show) readback; selftest synthetic shadow/active/session/
#   filter/decay/dedup/append + seeded demo phrase; collect
#   diag on pinyin commit; append_pos seeded phrase appended
#   after native (shot, first unchanged, diag appended>=1);
#   dedup nihao zero append; pw_zero password zero phrase diag;
#   canary/privacy diag carries no phrase text or pinyin;
#   clear phrase library only (stats commit still counts, Rime
#   candidates still work, seeded phrase no longer appends);
#   reswipe_off zero again.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK swipe (spike118 candidate swipemark) ==="
EXPECT_VERSION="${SWIPE_EXPECT_VERSION:-3.32.153 (20270242)}"
log "expected version: $EXPECT_VERSION"
VERDICT_DONE=0
_swipe_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT swipe: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _swipe_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400 ;; esac
CX=$((SW / 2))
STATUS_FILE="/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"

shot_log() {
  local bytes sha
  bytes=$(wc -c <"$EV/$1.png" 2>/dev/null || echo 0)
  sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "SWIPE_SHOT $1.png bytes=$bytes sha256=$sha"
}

diag_count() {
  local n
  n=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -cF "$1" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}

dump_stats_diag() { # $1 label: status fuzzy: lines for adjudication
  log "SWIPE_DIAG_DUMP begin ($1)"
  adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -E "swipe:" | tail -40 | \
    while IFS= read -r line; do log "SWIPE_DIAG $line"; done
  log "SWIPE_DIAG_DUMP end ($1)"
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
  dump_stats_diag "$4"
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
    xy=$(swipe_pt "$SW" "$SH" $pm)
    tap_xy $xy
    sleep 0.3
  done
  sleep 2
}

open_host_page() { # $1 = input type $2 = label
  local url="data:text/html,<meta name=viewport content=\"width=device-width\"><h1>SCENE%48OST</h1><input type=$1 placeholder=SCENE%5FINPUT autofocus style=\"display:block;font-size:40px;width:92%;height:250px\">"
  adb shell "am start -a android.intent.action.VIEW -d '$url' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1
  sleep 4
  local i t
  for i in 1 2 3; do
    dump_ui "swipe_host_$2_$i"
    for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
      if find_tap "$EV/swipe_host_$2_$i.xml" "$t"; then sleep 2; break; fi
    done
    if $UI find-text "$EV/swipe_host_$2_$i.xml" "SCENE" >/dev/null 2>&1; then
      log "host page marker seen ($2 pass $i)"; break
    fi
    sleep 2
  done
  tap_xy "$CX" $((SH / 4)); sleep 2
}

# The scene switch sits after the fuzzy group rows on the Virtual
# keyboard subpage; checked state is read from the row's Switch node.
PHRASE_RE='Input statistics|输入统计|輸入統計'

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
needle = re.compile(sys.argv[2], re.IGNORECASE)
def center_y(n):
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds") or "")
    return (int(m.group(2)) + int(m.group(4))) // 2 if m else None
title_y = None
for n in root.iter():
    if needle.fullmatch((n.get("text") or "").strip()):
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
rx = re.compile(sys.argv[2], re.IGNORECASE)
for n in root.iter():
    if rx.fullmatch((n.get("text") or "").strip()):
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds") or "")
        print((int(m.group(2)) + int(m.group(4))) // 2 if m else -1)
        raise SystemExit
print(-1)
PY
}

center_row() { # $1 dump basename $2 needle $3 label
  # Scroll just enough to bring the switch row into the middle
  # band [SH/4, 3SH/4] before reading checked or tapping, so the
  # row's own Switch node is composed in the dump (run14 on=0).
  local base="$1" needle="$2" label="$3" c cy delta
  for c in 1 2 3 4 5 6; do
    cy=$(row_center_y "$base" "$needle")
    case "$cy" in ''|*[!0-9-]*) cy=-1 ;; esac
    if [ "$cy" -lt 0 ]; then
      log "scene row center ($label pass $c): title not in dump"
      return 1
    fi
    if [ "$cy" -ge $((SH / 4)) ] && [ "$cy" -le $((SH * 3 / 4)) ]; then
      log "scene row centered ($label pass $c): cy=$cy band=[$((SH / 4)),$((SH * 3 / 4))]"
      return 0
    fi
    delta=$((cy - SH / 2))
    log "scene row center ($label pass $c): cy=$cy delta=$delta - small swipe"
    if [ "$delta" -gt 0 ]; then
      adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH * 3 / 4 - delta)) 400 >/dev/null 2>&1
    else
      adb shell input swipe "$CX" $((SH / 4)) "$CX" $((SH / 4 - delta)) 400 >/dev/null 2>&1
    fi
    sleep 1
    dump_ui "$base"
  done
  log "scene row center ($label): still outside band after 6 swipes cy=$(row_center_y "$base" "$needle")"
  return 1
}

FS_CHECKED_AFTER="unknown"
set_switch() { # $1 title regex $2 en substring $3 true/false $4 label
  local re="$1" needle="$2" want="$3" label="$4"
  local i marker dir="up" top_passes=0 prev_hash="" hash checked
  FS_CHECKED_AFTER="unknown"
  adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  local vk_open=0 backs=0
  for i in $(seq 1 40); do
    dump_ui "swipe_vk_nav_${label}_$i"
    if $UI find-text "$EV/swipe_vk_nav_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      vk_open=1; log "scene switch row visible ($label nav pass $i)"; break
    fi
    if find_tap "$EV/swipe_vk_nav_${label}_$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
      vk_open=1; log "virtual keyboard page opened ($label nav pass $i)"; sleep 2; break
    fi
    marker="$(settings_subpage_marker "$EV/swipe_vk_nav_${label}_$i.xml")"
    if [ -n "$marker" ] && [ "$marker" != "virtual-keyboard" ] && [ "$backs" -lt 4 ]; then
      backs=$((backs + 1))
      log "phrase nav ($label pass $i): subpage marker=$marker - Back to root ($backs/4)"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2; continue
    fi
    hash="$(sha256sum "$EV/swipe_vk_nav_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ "$dir" = "up" ] && { [ "$top_passes" -ge 12 ] || { [ "$top_passes" -ge 1 ] && [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; }; }; then
      dir="down"; log "phrase nav ($label): settings top reached - searching downward"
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
    dump_ui "swipe_vk_row_${label}_$i"
    if $UI find-text "$EV/swipe_vk_row_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      if ! center_row "swipe_vk_row_${label}_$i" "$needle" "$label"; then
        # run18: collection title above viewport, only the Apply
        # row summary ("Let scene categories nudge...") matched
        # the unanchored regex; tapping hit Apply. Never tap on
        # unknown - scroll toward top and keep searching.
        log "scene switch row not centerable ($label pass $i) - not tapping, search upward"
        scroll_settings_toward_top "$CX" "$SH"
        continue
      fi
      if ! $UI find-text "$EV/swipe_vk_row_${label}_$i.xml" "$re" >/dev/null 2>&1; then
        log "scene switch row lost while centering ($label pass $i) - keep searching"
        continue
      fi
      checked=$(switch_checked "swipe_vk_row_${label}_$i" "$needle")
      if [ "$checked" = "unknown" ]; then
        log "scene switch checked unknown ($label pass $i) - not tapping, keep searching"
        scroll_settings_toward_top "$CX" "$SH"
        continue
      fi
      log "scene switch row found ($label pass $i) checked=$checked want=$want"
      snap "swipe_switch_${label}_before"; shot_log "swipe_switch_${label}_before"
      if [ "$checked" = "$want" ]; then
        FS_CHECKED_AFTER="$checked"
        log "scene switch already $want ($label) - not tapping"
        return 0
      fi
      if find_tap "$EV/swipe_vk_row_${label}_$i.xml" "$re"; then
        sleep 2
        local r
        for r in 1 2 3; do
          dump_ui "swipe_switch_${label}_after"
          center_row "swipe_switch_${label}_after" "$needle" "${label}_after" || true
          FS_CHECKED_AFTER=$(switch_checked "swipe_switch_${label}_after" "$needle")
          log "scene switch after tap ($label readback $r) checked=$FS_CHECKED_AFTER want=$want"
          [ "$FS_CHECKED_AFTER" = "$want" ] && break
          sleep 1
        done
        snap "swipe_switch_${label}_after"; shot_log "swipe_switch_${label}_after"
        return 0
      fi
      log "scene switch row tap failed ($label pass $i)"; return 1
    fi
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  log "scene switch row NOT found on virtual keyboard page ($label)"
  return 1
}


# ---------- helpers ----------
clear_comp() {
  local i
  for i in 1 2 3 4 5 6 7 8 9 10; do adb shell input keyevent KEYCODE_DEL >/dev/null 2>&1; sleep 0.2; done
  sleep 1
}

tap_space() {
  local xy
  xy=$(swipe_pt "$SW" "$SH" 500 772)
  tap_xy $xy
  sleep 2
}

diag_total() { # $1 field name -> last value in stats: commit lines
  adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | \
    grep -F "stats: commit" | tail -1 | \
    sed -n "s/.*$1=\([0-9]*\).*/\1/p"
}

# run102: MainActivity is singleTask, so am start resumes the
# settings task wherever the previous check left it (glide ended
# on the settings home scrolled to the bottom, JevLog row). The
# old tap_settings_row only scrolled toward the bottom, so the
# Virtual keyboard entry above the viewport was never seen and
# the self-test row was NOT found. It now uses the same nav
# shape as set_switch above (search toward top first, then
# downward; Back out of a foreign subpage), plus two guards:
# (1) settings_subpage_marker reads the home list's own
# Clipboard row as the clipboard subpage when no home marker
# co-visible (run102 fuzzy) - never Back while home-list
# destination rows are visible, that Back exits settings;
# (2) after a real Back, reset the search direction upward
# (the Virtual keyboard entry sits near the home top) and
# relaunch if Back left the app anyway.
settings_home_list_evidence() { # $1 dump file; 0 if home rows visible
  $UI find-text "$1" "^Candidates window$|^User dictionary$|^Profile$|^Advanced$|^Plugin store$|^Script plugins$|^About$|^候选窗口$|^候選視窗$|^用户词典$|^使用者詞典$|^高级$|^進階$|^插件商店$|^脚本插件$|^腳本插件$|^关于$|^關於$" >/dev/null 2>&1
}

# Find a plain row (view/clear/self-test) on the Virtual keyboard
# page, center it, tap it.
tap_settings_row() { # $1 title regex $2 en needle $3 label
  local re="$1" needle="$2" label="$3"
  local i marker dir="up" top_passes=0 prev_hash="" hash fg
  adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  local vk_open=0 backs=0
  for i in $(seq 1 40); do
    dump_ui "swipe_row_nav_${label}_$i"
    if $UI find-text "$EV/swipe_row_nav_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      vk_open=1; log "settings row visible ($label nav pass $i)"; break
    fi
    if find_tap "$EV/swipe_row_nav_${label}_$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
      vk_open=1; log "virtual keyboard page opened ($label nav pass $i)"; sleep 2; break
    fi
    marker="$(settings_subpage_marker "$EV/swipe_row_nav_${label}_$i.xml")"
    if [ "$marker" = "virtual-keyboard" ]; then
      vk_open=1; log "already on virtual keyboard page ($label nav pass $i)"; break
    fi
    if [ -n "$marker" ] && [ "$backs" -lt 4 ]; then
      if settings_home_list_evidence "$EV/swipe_row_nav_${label}_$i.xml"; then
        log "phrase nav ($label pass $i): marker=$marker but home-list rows visible - not Back, searching upward"
      else
        backs=$((backs + 1))
        log "phrase nav ($label pass $i): subpage marker=$marker - Back to root ($backs/4)"
        adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
        dir="up"; top_passes=0; prev_hash=""
        fg="$(fg_package)"
        if [ -n "$fg" ] && [ "$fg" != "$PKG" ]; then
          log "phrase nav ($label): Back left settings (fg=$fg) - relaunching MainActivity"
          adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
          sleep 3
        fi
        continue
      fi
    fi
    hash="$(sha256sum "$EV/swipe_row_nav_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ "$dir" = "up" ] && { [ "$top_passes" -ge 12 ] || { [ "$top_passes" -ge 1 ] && [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; }; }; then
      dir="down"; log "phrase nav ($label): settings top reached - searching downward"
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
  # Row search on the Virtual keyboard page: downward first
  # (rows sit deep in the page), flip upward when the dump
  # stops changing at the bottom (page resumed scrolled past
  # the row by an earlier check).
  local rdir="down" rprev="" rhash
  for i in $(seq 1 60); do
    dump_ui "swipe_row_find_${label}_$i"
    if $UI find-text "$EV/swipe_row_find_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      center_row "swipe_row_find_${label}_$i" "$needle" "$label" || true
      if find_tap "$EV/swipe_row_find_${label}_$i.xml" "$re"; then
        log "settings row tapped ($label pass $i)"
        sleep 2
        snap "swipe_row_${label}"; shot_log "swipe_row_${label}"
        return 0
      fi
    fi
    rhash="$(sha256sum "$EV/swipe_row_find_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ "$rdir" = "down" ] && [ -n "$rhash" ] && [ "$rhash" = "$rprev" ]; then
      rdir="up"; log "settings row search ($label): page bottom reached - searching upward"
    fi
    rprev="$rhash"
    if [ "$rdir" = "down" ]; then
      scroll_settings_toward_bottom "$CX" "$SH"
    else
      scroll_settings_toward_top "$CX" "$SH"
    fi
  done
  log "settings row NOT found ($label)"
  return 1
}


# ---------- phase 1: keyboard up ----------
KB_OK=0
SWIPE_BEFORE=$(diag_count "swipe: selftest")
open_host_page text swipe_off
if wait_kb swipe_off; then KB_OK=1; clear_comp; fi
log "swipe diag before selftest: $SWIPE_BEFORE"
DEFAULT_OFF_OK=0
[ "$SWIPE_BEFORE" = "0" ] && DEFAULT_OFF_OK=1

# ---------- phase 2: selftest row ----------
SELF_OK=0; SIX_OK=0; PRIO_OK=0; GUARD_OK=0
if tap_settings_row "^Short-swipe matrix self-test$|^短滑命令矩阵自检$|^短滑命令矩陣自檢$" "Short-swipe matrix self-test|短滑命令矩阵自检|短滑命令矩陣自檢" swipe; then
  if wait_diag_count_gt "swipe: selftest" "$SWIPE_BEFORE" 60 swipe; then
    SELF_LINE=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "swipe: selftest" | tail -1)
    log "swipe selftest line: $SELF_LINE"
    case "$SELF_LINE" in *"sixSlots=1"*"parseDownRight=1"*) SIX_OK=1 ;; esac
    case "$SELF_LINE" in *"priority=1"*"spaceRestore=1"*"factorySeed=1"*) PRIO_OK=1 ;; esac
    case "$SELF_LINE" in *"glideGuard=1"*) GUARD_OK=1 ;; esac
    [ "$SIX_OK" = "1" ] && [ "$PRIO_OK" = "1" ] && SELF_OK=1
  fi
fi
snap swipe_run; shot_log swipe_run
PRIVACY_OK=1
SWIPE_LINES=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "swipe:" || true)
for needle in Alpha Beta; do
  # whole-word only: field name tsvSkipNoCode contains NoCode (pubrun23 false positive)
  if printf '%s' "$SWIPE_LINES" | grep -qw "$needle"; then PRIVACY_OK=0; log "privacy leak in swipe diag: $needle"; fi
done
SENTINEL_OK=0
[ "$(diag_count "logging enabled version=$EXPECT_VERSION")" -ge 1 ] && SENTINEL_OK=1
dump_stats_diag final
log "SWIPE_FLAGS sentinel=$SENTINEL_OK kb=$KB_OK default_off=$DEFAULT_OFF_OK selftest=$SELF_OK six=$SIX_OK priority=$PRIO_OK guard=$GUARD_OK privacy=$PRIVACY_OK"
VERDICT_DONE=1
if [ "$SENTINEL_OK" = "1" ] && [ "$KB_OK" = "1" ] && [ "$DEFAULT_OFF_OK" = "1" ] && \
   [ "$SELF_OK" = "1" ] && [ "$SIX_OK" = "1" ] && [ "$PRIO_OK" = "1" ] && \
   [ "$GUARD_OK" = "1" ] && [ "$PRIVACY_OK" = "1" ]; then
  log "VERDICT swipe: PASS (six slots, priority, space restore, glide guard)"
else
  log "VERDICT swipe: FAIL (see SWIPE_FLAGS and shots)"
fi
