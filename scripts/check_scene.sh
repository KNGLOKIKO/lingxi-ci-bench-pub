#!/usr/bin/env bash
# spike116: scene-category buckets.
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
#   restore_off zero again.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK scene (spike116 scene-category buckets) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.117 (20270206)}"
log "expected version: $EXPECT_VERSION"
VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT scene: INCONCLUSIVE (script aborted before verdict section; see log above)"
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
  log "SCENE_SHOT $1.png bytes=$bytes sha256=$sha"
}

diag_count() {
  local n
  n=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -cF "$1" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}

dump_stats_diag() { # $1 label: status fuzzy: lines for adjudication
  log "SCENE_DIAG_DUMP begin ($1)"
  adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -E "scene:|stats:" | tail -40 | \
    while IFS= read -r line; do log "SCENE_DIAG $line"; done
  log "SCENE_DIAG_DUMP end ($1)"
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
    xy=$(bench_pt "$SW" "$SH" $pm)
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
    dump_ui "scene_host_$2_$i"
    for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
      if find_tap "$EV/scene_host_$2_$i.xml" "$t"; then sleep 2; break; fi
    done
    if $UI find-text "$EV/scene_host_$2_$i.xml" "SCENE" >/dev/null 2>&1; then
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
    dump_ui "scene_vk_nav_${label}_$i"
    if $UI find-text "$EV/scene_vk_nav_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      vk_open=1; log "scene switch row visible ($label nav pass $i)"; break
    fi
    if find_tap "$EV/scene_vk_nav_${label}_$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
      vk_open=1; log "virtual keyboard page opened ($label nav pass $i)"; sleep 2; break
    fi
    marker="$(settings_subpage_marker "$EV/scene_vk_nav_${label}_$i.xml")"
    if [ -n "$marker" ] && [ "$marker" != "virtual-keyboard" ] && [ "$backs" -lt 4 ]; then
      backs=$((backs + 1))
      log "phrase nav ($label pass $i): subpage marker=$marker - Back to root ($backs/4)"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2; continue
    fi
    hash="$(sha256sum "$EV/scene_vk_nav_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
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
    dump_ui "scene_vk_row_${label}_$i"
    if $UI find-text "$EV/scene_vk_row_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      if ! center_row "scene_vk_row_${label}_$i" "$needle" "$label"; then
        # run18: collection title above viewport, only the Apply
        # row summary ("Let scene categories nudge...") matched
        # the unanchored regex; tapping hit Apply. Never tap on
        # unknown - scroll toward top and keep searching.
        log "scene switch row not centerable ($label pass $i) - not tapping, search upward"
        scroll_settings_toward_top "$CX" "$SH"
        continue
      fi
      if ! $UI find-text "$EV/scene_vk_row_${label}_$i.xml" "$re" >/dev/null 2>&1; then
        log "scene switch row lost while centering ($label pass $i) - keep searching"
        continue
      fi
      checked=$(switch_checked "scene_vk_row_${label}_$i" "$needle")
      if [ "$checked" = "unknown" ]; then
        log "scene switch checked unknown ($label pass $i) - not tapping, keep searching"
        scroll_settings_toward_top "$CX" "$SH"
        continue
      fi
      log "scene switch row found ($label pass $i) checked=$checked want=$want"
      snap "scene_switch_${label}_before"; shot_log "scene_switch_${label}_before"
      if [ "$checked" = "$want" ]; then
        FS_CHECKED_AFTER="$checked"
        log "scene switch already $want ($label) - not tapping"
        return 0
      fi
      if find_tap "$EV/scene_vk_row_${label}_$i.xml" "$re"; then
        sleep 2
        local r
        for r in 1 2 3; do
          dump_ui "scene_switch_${label}_after"
          center_row "scene_switch_${label}_after" "$needle" "${label}_after" || true
          FS_CHECKED_AFTER=$(switch_checked "scene_switch_${label}_after" "$needle")
          log "scene switch after tap ($label readback $r) checked=$FS_CHECKED_AFTER want=$want"
          [ "$FS_CHECKED_AFTER" = "$want" ] && break
          sleep 1
        done
        snap "scene_switch_${label}_after"; shot_log "scene_switch_${label}_after"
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
  xy=$(bench_pt "$SW" "$SH" 500 772)
  tap_xy $xy
  sleep 2
}

diag_total() { # $1 field name -> last value in stats: commit lines
  adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | \
    grep -F "stats: commit" | tail -1 | \
    sed -n "s/.*$1=\([0-9]*\).*/\1/p"
}

# Find a plain row (view/clear/self-test) on the Virtual keyboard
# page by scrolling down, center it, tap it.
tap_settings_row() { # $1 title regex $2 en needle $3 label
  local re="$1" needle="$2" label="$3" i
  adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  # Reuse switch navigation shape: if the row is not visible, open
  # Virtual keyboard first (same search as set_switch, condensed
  # by searching for the row while scrolling both pages).
  for i in $(seq 1 40); do
    dump_ui "scene_row_nav_${label}_$i"
    if $UI find-text "$EV/scene_row_nav_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      center_row "scene_row_nav_${label}_$i" "$needle" "$label" || true
      if find_tap "$EV/scene_row_nav_${label}_$i.xml" "$re"; then
        log "settings row tapped ($label pass $i)"
        sleep 2
        snap "scene_row_${label}"; shot_log "scene_row_${label}"
        return 0
      fi
    fi
    if find_tap "$EV/scene_row_nav_${label}_$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
      log "virtual keyboard page opened ($label nav pass $i)"
      sleep 2
      continue
    fi
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  log "settings row NOT found ($label)"
  return 1
}

# ---------- phase 1: default OFF, zero collection ----------
KB_OK=0; DEFAULT_OFF_OK=0
SCENE_BEFORE=$(diag_count "scene:")
open_host_page text scene_off
if wait_kb scene_off; then
  KB_OK=1
  type_pinyin "nihao"
  tap_space
  snap scene_default_off; shot_log scene_default_off
  SCENE_AFTER=$(diag_count "scene:")
  log "default-off scene diag $SCENE_BEFORE->$SCENE_AFTER"
  [ "$SCENE_AFTER" = "$SCENE_BEFORE" ] && DEFAULT_OFF_OK=1
  clear_comp
fi

# ---------- phase 2: switches ON (stats + scene, apply stays off) ----------
ON_OK=0
set_switch "^Input statistics$|^输入统计$|^輸入統計$" "Input statistics|输入统计|輸入統計" true stats_on
[ "$FS_CHECKED_AFTER" = "true" ] && ON_OK=1
set_switch "^Scene categories$|^场景类别$|^場景類別$" "Scene categories|场景类别|場景類別" true scene_on
[ "$FS_CHECKED_AFTER" = "true" ] || ON_OK=0
log "switches on readback on_ok=$ON_OK (apply switch left off: shadow)"

# ---------- phase 3: self-test synthetic + seed ----------
CLASSIFY_OK=0; COLD_OK=0; ALPHA_OK=0; DECAY_OK=0; EXACT_SELF_OK=0
if tap_settings_row "^Statistics self-test$|^统计自检$|^統計自檢$" "Statistics self-test|统计自检|統計自檢" selftest; then
  if wait_diag_count_gt "scene: selftest seeded=1" 0 15 seed; then
    SELF_LINE=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "scene: selftest classifyOk" | tail -1)
    log "scene selftest line: $SELF_LINE"
    case "$SELF_LINE" in *"classifyOk=1"*"sensitiveOk=1"*) CLASSIFY_OK=1 ;; esac
    case "$SELF_LINE" in *"coldOk=1"*) COLD_OK=1 ;; esac
    case "$SELF_LINE" in *"alphaOk=1"*"clampOk=1"*) ALPHA_OK=1 ;; esac
    case "$SELF_LINE" in *"decayOk=1"*) DECAY_OK=1 ;; esac
    case "$SELF_LINE" in *"exactGuardOk=1"*) EXACT_SELF_OK=1 ;; esac
  fi
fi

# ---------- phase 4: bucket + collect + exact first ----------
COLLECT_OK=0; EXACT_OK=0
BUCKET_BEFORE=$(diag_count "scene: bucket=")
COLLECT_BEFORE=$(diag_count "scene: collect")
open_host_page text scene_on
if wait_kb scene_on; then
  sleep 2
  BUCKET_AFTER=$(diag_count "scene: bucket=")
  BUCKET_LINE=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "scene: bucket=" | tail -1)
  log "bucket diag $BUCKET_BEFORE->$BUCKET_AFTER line: $BUCKET_LINE"
  [ "$BUCKET_AFTER" -gt "$BUCKET_BEFORE" ] || CLASSIFY_OK=0
  type_pinyin "nihao"
  sleep 2
  snap scene_exact; shot_log scene_exact
  tap_space
  sleep 2
  COLLECT_AFTER=$(diag_count "scene: collect")
  log "collect diag $COLLECT_BEFORE->$COLLECT_AFTER"
  [ "$COLLECT_AFTER" -gt "$COLLECT_BEFORE" ] && COLLECT_OK=1
  # Exact first: native top untouched (shot adjudication) and
  # shadow-only influence (apply off, applied never 1).
  APPLIED=$(diag_count "applied=1")
  log "scene applied=1 lines: $APPLIED (shadow only)"
  if [ "$EXACT_SELF_OK" = "1" ] && [ "$APPLIED" = "0" ]; then EXACT_OK=1; fi
  clear_comp
fi
[ "$COLLECT_OK" = "1" ] || CLASSIFY_OK=0

# ---------- phase 5: password zero ----------
PW_OK=0
SCENE_BEFORE=$(diag_count "scene:")
open_host_page password scene_pw
if wait_kb scene_pw; then
  type_pinyin "nihao"
  tap_space
  snap scene_password; shot_log scene_password
  SCENE_AFTER=$(diag_count "scene:")
  log "password scene diag $SCENE_BEFORE->$SCENE_AFTER"
  [ "$SCENE_AFTER" = "$SCENE_BEFORE" ] && PW_OK=1
  clear_comp
fi

# ---------- phase 6: clear scene only ----------
CLEAR_OK=0
CLEARED_BEFORE=$(diag_count "scene: cleared")
if tap_settings_row "^Clear scene category data$|^清空场景类别数据$|^清空場景類別資料$" "Clear scene category data|清空场景类别数据|清空場景類別資料" clear; then
  if wait_diag_count_gt "scene: cleared" "$CLEARED_BEFORE" 15 clear; then
    CLEAR_LINE=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "scene: cleared" | tail -1)
    log "clear line: $CLEAR_LINE"
    STATS_BEFORE=$(diag_count "stats: commit")
    open_host_page text scene_clear
    if wait_kb scene_clear; then
      type_pinyin "nihao"
      tap_space
      sleep 2
      STATS_AFTER=$(diag_count "stats: commit")
      log "after-clear stats commit diag $STATS_BEFORE->$STATS_AFTER (stats untouched)"
      case "$CLEAR_LINE" in *"phrases=untouched"*"rimeUserDict=untouched"*)
        [ "$STATS_AFTER" -gt "$STATS_BEFORE" ] && CLEAR_OK=1 ;;
      esac
      clear_comp
    fi
  fi
fi

# ---------- phase 7: restore OFF, zero again ----------
RESTORE_OK=0
set_switch "^Scene categories$|^场景类别$|^場景類別$" "Scene categories|场景类别|場景類別" false scene_restore
[ "$FS_CHECKED_AFTER" = "false" ] && RESTORE_OK=1
set_switch "^Input statistics$|^输入统计$|^輸入統計$" "Input statistics|输入统计|輸入統計" false stats_restore
[ "$FS_CHECKED_AFTER" = "false" ] || RESTORE_OK=0
SCENE_BEFORE=$(diag_count "scene:")
open_host_page text scene_restore
if wait_kb scene_restore; then
  type_pinyin "nihao"
  tap_space
  SCENE_AFTER=$(diag_count "scene:")
  log "restore-off scene diag $SCENE_BEFORE->$SCENE_AFTER"
  [ "$SCENE_AFTER" != "$SCENE_BEFORE" ] && RESTORE_OK=0
  clear_comp
fi

CANARY_OK=1; PRIVACY_OK=1
SCENE_LINES=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "scene:" || true)
for needle in com.android.chrome com.lingxi.inputmethod packageName; do
  case "$SCENE_LINES" in *"$needle"*) CANARY_OK=0; log "canary package leak in scene diag: $needle" ;; esac
done
for needle in lingxiceshi nihao; do
  case "$SCENE_LINES" in *"$needle"*) PRIVACY_OK=0; log "privacy leak in scene diag: $needle" ;; esac
done
SENTINEL_OK=0
[ "$(diag_count "logging enabled version=$EXPECT_VERSION")" -ge 1 ] && SENTINEL_OK=1

dump_stats_diag final
log "SCENE_FLAGS sentinel=$SENTINEL_OK kb=$KB_OK default_off=$DEFAULT_OFF_OK on=$ON_OK classify=$CLASSIFY_OK cold_start=$COLD_OK alpha_cap=$ALPHA_OK exact_first=$EXACT_OK pw_zero=$PW_OK canary_pkg=$CANARY_OK clear=$CLEAR_OK decay=$DECAY_OK restore_off=$RESTORE_OK privacy=$PRIVACY_OK"
VERDICT_DONE=1
if [ "$SENTINEL_OK" = "1" ] && [ "$KB_OK" = "1" ] && [ "$DEFAULT_OFF_OK" = "1" ] && \
   [ "$ON_OK" = "1" ] && [ "$CLASSIFY_OK" = "1" ] && [ "$COLD_OK" = "1" ] && \
   [ "$ALPHA_OK" = "1" ] && [ "$EXACT_OK" = "1" ] && [ "$PW_OK" = "1" ] && \
   [ "$CANARY_OK" = "1" ] && [ "$CLEAR_OK" = "1" ] && [ "$DECAY_OK" = "1" ] && \
   [ "$RESTORE_OK" = "1" ] && [ "$PRIVACY_OK" = "1" ]; then
  log "VERDICT scene: PASS (default off zero, switches on shadow, selftest classify/cold/alpha/decay/exact, bucket+collect diag, exact first applied=0, password zero, canary clean, clear scene only, restore off zero; shots for exact adjudication)"
else
  log "VERDICT scene: FAIL (see SCENE_FLAGS and shots)"
fi
