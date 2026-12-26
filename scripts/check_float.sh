#!/usr/bin/env bash
# spike126: floating keyboard observation + settings closure.
# Criteria: default_off (no float: mode=on before toggle);
# selftest synthetic clamp/snap/fraction/scaleClamp/modeTable/
# defaultPos/bucket; toggle settings switch on (diag float: mode=on)
# then off (mode=off, restore_off); reset row (diag float: reset);
# privacy diag counts/buckets only. Drag/resize/snap/collapse
# gestures are covered by geometry selftest + diag hooks; adb
# swipe equivalence is not asserted (consult pending).
# spike147 conflict surfaces, bench-feasible subset only:
#  - popup_touchable: long-press inside the float card; the IME
#    touchable region must gain a rect or expand beyond the card
#    union (popup bounds merged into touchable, spike147 audit).
#  - landscape_card / landscape_restore: rotate the emulator to
#    landscape with float on; card union must stay inside the
#    landscape display and narrower than full width (card never
#    split/full-cover), then restore portrait and re-check.
# Not bench-assertable, deliberately no fake criteria:
#  - split-screen fallback: no reliable adb split entry for the
#    Chrome data-page host with IME focus on the GH emulator;
#    substitute is the landscape width criterion above (display
#    size, not host shape, drives the split/landscape decision)
#    plus real-device check.
#  - physical keyboard cut-in: product filters synthetic adb keys
#    (deviceId<0 / virtual) by design, so useVirtualKeyboard=false
#    cannot be forced from the bench; substitute is the physkb
#    selftest/diag surface and real-device check.
#  - translate strip overlay in float mode: toolbar coordinates
#    inside card geometry are uncalibrated and strip state needs
#    translate enable/model; substitute is check_translate docked
#    fixed-height proof (same InputView fixed-height path counts
#    the strip, spike99) plus float_on screenshot review.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK float (spike126 floating keyboard) ==="
EXPECT_VERSION="${FLOAT_EXPECT_VERSION:-3.32.147 (20270236)}"
log "expected version: $EXPECT_VERSION"
VERDICT_DONE=0
_float_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT float: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _float_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400 ;; esac
CX=$((SW / 2))
STATUS_FILE="/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"

shot_log() {
  local bytes sha
  bytes=$(wc -c <"$EV/$1.png" 2>/dev/null || echo 0)
  sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "FLOAT_SHOT $1.png bytes=$bytes sha256=$sha"
}

diag_count() {
  local n
  n=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -cF "$1" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}

dump_stats_diag() { # $1 label: status fuzzy: lines for adjudication
  log "FLOAT_DIAG_DUMP begin ($1)"
  adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -E "float:" | tail -40 | \
    while IFS= read -r line; do log "FLOAT_DIAG $line"; done
  log "FLOAT_DIAG_DUMP end ($1)"
}

touchable_rects() { # echoes "n x1 y1 x2 y2" union of IME touchable rects
  adb shell dumpsys window windows 2>/dev/null | python3 -c '
import re, sys
text = sys.stdin.read()
blocks = re.split(r"(?=^  Window #\d+ )", text, flags=re.M)
for b in blocks:
    if b.startswith("  Window #") and "InputMethod" in b.split("\n", 1)[0]:
        m = re.search(r"touchable region=SkRegion\((.*)\)", b)
        if not m:
            continue
        rects = [(int(a), int(c), int(d), int(e)) for a, c, d, e in
                 re.findall(r"\((\d+),(\d+),(\d+),(\d+)\)", m.group(1))]
        rects = [r for r in rects if r[2] > r[0] and r[3] > r[1]]
        if rects:
            print(len(rects), min(r[0] for r in rects), min(r[1] for r in rects),
                  max(r[2] for r in rects), max(r[3] for r in rects))
            raise SystemExit
print("0 0 0 0 0")
' 2>/dev/null || echo "0 0 0 0 0"
}

png_size() { # $1 shot basename -> "W H" from PNG IHDR
  python3 -c '
import struct, sys
try:
    with open(sys.argv[1], "rb") as f:
        head = f.read(24)
    w, h = struct.unpack(">II", head[16:24])
    print(w, h)
except Exception:
    print("0 0")
' "$EV/$1.png" 2>/dev/null || echo "0 0"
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
    dump_ui "float_host_$2_$i"
    for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
      if find_tap "$EV/float_host_$2_$i.xml" "$t"; then sleep 2; break; fi
    done
    if $UI find-text "$EV/float_host_$2_$i.xml" "SCENE" >/dev/null 2>&1; then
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
    dump_ui "float_vk_nav_${label}_$i"
    if $UI find-text "$EV/float_vk_nav_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      vk_open=1; log "scene switch row visible ($label nav pass $i)"; break
    fi
    if find_tap "$EV/float_vk_nav_${label}_$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
      vk_open=1; log "virtual keyboard page opened ($label nav pass $i)"; sleep 2; break
    fi
    marker="$(settings_subpage_marker "$EV/float_vk_nav_${label}_$i.xml")"
    if [ -n "$marker" ] && [ "$marker" != "virtual-keyboard" ] && [ "$backs" -lt 4 ]; then
      backs=$((backs + 1))
      log "phrase nav ($label pass $i): subpage marker=$marker - Back to root ($backs/4)"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2; continue
    fi
    hash="$(sha256sum "$EV/float_vk_nav_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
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
    dump_ui "float_vk_row_${label}_$i"
    if $UI find-text "$EV/float_vk_row_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      if ! center_row "float_vk_row_${label}_$i" "$needle" "$label"; then
        # run18: collection title above viewport, only the Apply
        # row summary ("Let scene categories nudge...") matched
        # the unanchored regex; tapping hit Apply. Never tap on
        # unknown - scroll toward top and keep searching.
        log "scene switch row not centerable ($label pass $i) - not tapping, search upward"
        scroll_settings_toward_top "$CX" "$SH"
        continue
      fi
      if ! $UI find-text "$EV/float_vk_row_${label}_$i.xml" "$re" >/dev/null 2>&1; then
        log "scene switch row lost while centering ($label pass $i) - keep searching"
        continue
      fi
      checked=$(switch_checked "float_vk_row_${label}_$i" "$needle")
      if [ "$checked" = "unknown" ]; then
        log "scene switch checked unknown ($label pass $i) - not tapping, keep searching"
        scroll_settings_toward_top "$CX" "$SH"
        continue
      fi
      log "scene switch row found ($label pass $i) checked=$checked want=$want"
      snap "float_switch_${label}_before"; shot_log "float_switch_${label}_before"
      if [ "$checked" = "$want" ]; then
        FS_CHECKED_AFTER="$checked"
        log "scene switch already $want ($label) - not tapping"
        return 0
      fi
      if find_tap "$EV/float_vk_row_${label}_$i.xml" "$re"; then
        sleep 2
        local r
        for r in 1 2 3; do
          dump_ui "float_switch_${label}_after"
          center_row "float_switch_${label}_after" "$needle" "${label}_after" || true
          FS_CHECKED_AFTER=$(switch_checked "float_switch_${label}_after" "$needle")
          log "scene switch after tap ($label readback $r) checked=$FS_CHECKED_AFTER want=$want"
          [ "$FS_CHECKED_AFTER" = "$want" ] && break
          sleep 1
        done
        snap "float_switch_${label}_after"; shot_log "float_switch_${label}_after"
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
    dump_ui "float_row_nav_${label}_$i"
    if $UI find-text "$EV/float_row_nav_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      center_row "float_row_nav_${label}_$i" "$needle" "$label" || true
      if find_tap "$EV/float_row_nav_${label}_$i.xml" "$re"; then
        log "settings row tapped ($label pass $i)"
        sleep 2
        snap "float_row_${label}"; shot_log "float_row_${label}"
        return 0
      fi
    fi
    if find_tap "$EV/float_row_nav_${label}_$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
      log "virtual keyboard page opened ($label nav pass $i)"
      sleep 2
      continue
    fi
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  log "settings row NOT found ($label)"
  return 1
}


# ---------- phase 1: keyboard up, default off ----------
KB_OK=0
FLOAT_BEFORE=$(diag_count "float: selftest")
MODE_ON_BEFORE=$(diag_count "float: mode=on")
open_host_page text float_off
if wait_kb float_off; then KB_OK=1; clear_comp; fi
log "float diag before: selftest=$FLOAT_BEFORE mode_on=$MODE_ON_BEFORE"
DEFAULT_OFF_OK=0
[ "$MODE_ON_BEFORE" = "0" ] && DEFAULT_OFF_OK=1

# ---------- phase 2: selftest row ----------
SELF_OK=0; GEOM_OK=0; MODE_OK=0; BUCKET_OK=0; TOUCH_OK=0; FLOOR_OK=0
if tap_settings_row "^Floating keyboard self-test$|^悬浮键盘自检$|^懸浮鍵盤自檢$" "Floating keyboard self-test|悬浮键盘自检|懸浮鍵盤自檢" float; then
  if wait_diag_count_gt "float: selftest" "$FLOAT_BEFORE" 60 float; then
    SELF_LINE=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "float: selftest" | tail -1)
    log "float selftest line: $SELF_LINE"
    case "$SELF_LINE" in *"clamp=1"*"snap=1"*"fraction=1"*"scaleClamp=1"*) GEOM_OK=1 ;; esac
    case "$SELF_LINE" in *"modeTable=1"*"defaultPos=1"*) MODE_OK=1 ;; esac
    case "$SELF_LINE" in *"bucket=1"*) BUCKET_OK=1 ;; esac
    case "$SELF_LINE" in *"touch48=1"*"minWidth=1"*"landscapeMin=1"*"narrowFit=1"*) TOUCH_OK=1 ;; esac
    case "$SELF_LINE" in *"heightFloor=1"*"keyFloor=1"*"boundsClamp=1"*) FLOOR_OK=1 ;; esac
    [ "$GEOM_OK" = "1" ] && [ "$MODE_OK" = "1" ] && [ "$BUCKET_OK" = "1" ] && [ "$TOUCH_OK" = "1" ] && [ "$FLOOR_OK" = "1" ] && SELF_OK=1
  fi
fi

# ---------- phase 3: toggle on via settings switch, reset, off ----------
TOGGLE_OK=0; RESET_OK=0; RESTORE_OK=0
MODE_ON_MID=$(diag_count "float: mode=on")
if set_switch "^Floating keyboard$|^悬浮键盘$|^懸浮鍵盤$" "Floating keyboard|悬浮键盘|懸浮鍵盤" true float_on; then
  [ "$FS_CHECKED_AFTER" = "true" ] && TOGGLE_OK=1
fi
# diag mode=on fires when IME next applies; reopen host to trigger
open_host_page text float_on_host
wait_kb float_on_host || true
sleep 2
if [ "$(diag_count "float: mode=on")" -gt "$MODE_ON_MID" ]; then TOGGLE_OK=1; fi
snap float_on; shot_log float_on

# ---------- phase 3b: conflict surfaces (popup + landscape) ----------
POPUP_OK=0; LAND_OK=0; LAND_RESTORE_OK=0
read -r PN PX1 PY1 PX2 PY2 <<<"$(touchable_rects)"
log "FLOAT_CARD portrait rects=$PN union=[$PX1 $PY1 $PX2 $PY2] screen=${SW}x${SH}"
if [ "${PN:-0}" -ge 1 ] && [ "$PX2" -gt "$PX1" ] && [ "$PY2" -gt "$PY1" ]; then
  for attempt in "500 480" "350 580" "650 680"; do
    read -r ax_pm ay_pm <<<"$attempt"
    ax=$((PX1 + (PX2 - PX1) * ax_pm / 1000))
    ay=$((PY1 + (PY2 - PY1) * ay_pm / 1000))
    log "FLOAT_POPUP attempt pm=($ax_pm,$ay_pm) xy=($ax,$ay) baseline rects=$PN union=[$PX1 $PY1 $PX2 $PY2]"
    adb shell input swipe "$ax" "$ay" "$ax" "$ay" 900 >/dev/null 2>&1
    sleep 2
    read -r QN QX1 QY1 QX2 QY2 <<<"$(touchable_rects)"
    log "FLOAT_POPUP after rects=$QN union=[$QX1 $QY1 $QX2 $QY2]"
    snap "float_popup_attempt_${ax_pm}_${ay_pm}"; shot_log "float_popup_attempt_${ax_pm}_${ay_pm}"
    if [ "${QN:-0}" -gt "$PN" ] || [ "$QY1" -lt $((PY1 - 20)) ] || \
       [ "$QX1" -lt $((PX1 - 20)) ] || [ "$QX2" -gt $((PX2 + 20)) ]; then
      POPUP_OK=1
      log "FLOAT_POPUP proven: touchable expanded beyond card (rects $PN->$QN)"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
      break
    fi
    log "FLOAT_POPUP not proven at pm=($ax_pm,$ay_pm) - trying next key position"
  done
else
  log "FLOAT_POPUP bench_fail: no float card touchable union in portrait (float on state unproven)"
fi
# Back may have hidden the keyboard; a residual bottom-strip touchable
# rect (run79: [0 2274 1080 2400]) survives hiding, so rect count alone
# cannot prove the card is up. Always refocus the host input and require
# a card-height union before rotating.
for refocus_try in 1 2 3; do
  tap_xy "$CX" $((SH / 4)); sleep 2
  read -r RN RX1 RY1 RX2 RY2 <<<"$(touchable_rects)"
  log "FLOAT_CARD refocus try $refocus_try rects=$RN union=[$RX1 $RY1 $RX2 $RY2]"
  [ "${RN:-0}" -ge 1 ] && [ $((RY2 - RY1)) -gt 300 ] && break
  open_host_page text float_conflict_refocus
  sleep 2
done
# Landscape: rotate display, card must stay in-bounds, not full width.
adb shell settings put system accelerometer_rotation 0 >/dev/null 2>&1
adb shell settings put system user_rotation 1 >/dev/null 2>&1
LW=0; LH=0
for i in $(seq 1 10); do
  sleep 2
  snap float_landscape_probe
  read -r LW LH <<<"$(png_size float_landscape_probe)"
  log "FLOAT_LANDSCAPE probe $i shot=${LW}x${LH}"
  [ "${LW:-0}" -gt "${LH:-0}" ] && break
done
if [ "${LW:-0}" -le "${LH:-0}" ]; then
  log "FLOAT_LANDSCAPE bench_fail: rotation not applied (shot still ${LW}x${LH}), product not judged"
else
  # run79: tap at LH/4 landed above the host input box (box top ~350px
  # of 1080) and the keyboard, hidden by the popup Back, never reopened.
  # Tap the input-box centre (55% height) whenever no card-height union
  # is present; do not tap blindly over a visible card.
  # run80: rotation hid the keyboard yet the IME window kept a
  # card-height landscape union ([136 116 2431 1080]) and the
  # screenshot showed no keyboard at all -- union height alone cannot
  # prove visibility (same stale-region trap as the run79 bottom
  # strip, one size up). Require dumpsys mInputShown=true for the
  # card verdict, and tap the input centre whenever not shown,
  # regardless of union height.
  for i in $(seq 1 10); do
    read -r LN LX1 LY1 LX2 LY2 <<<"$(touchable_rects)"
    LSHOWN=$(adb shell dumpsys input_method 2>/dev/null | tr -d '\r' | grep -oE 'mInputShown=(true|false)' | head -1 | cut -d= -f2)
    log "FLOAT_LANDSCAPE card probe $i rects=$LN union=[$LX1 $LY1 $LX2 $LY2] display=${LW}x${LH} shown=${LSHOWN:-unknown}"
    if [ "$LSHOWN" = "true" ] && [ "${LN:-0}" -ge 1 ] && [ "$LX1" -ge -40 ] && [ "$LY1" -ge 0 ] && \
       [ "$LX2" -le $((LW + 40)) ] && [ "$LY2" -le $((LH + 40)) ] && \
       [ $((LX2 - LX1)) -lt "$LW" ] && [ $((LX2 - LX1)) -gt 200 ] && \
       [ $((LY2 - LY1)) -gt 250 ]; then
      LAND_OK=1; break
    fi
    if [ "$LSHOWN" != "true" ] || [ $((LY2 - LY1)) -le 250 ]; then
      tap_xy $((LW / 2)) $((LH * 55 / 100)); sleep 2
    else
      sleep 2
    fi
  done
  snap float_landscape_on; shot_log float_landscape_on
  [ "$LAND_OK" = "1" ] || log "FLOAT_LANDSCAPE product_fail: card union out of bounds or full-width in landscape (see probes)"
fi
# Restore portrait regardless; later checks assume portrait.
adb shell settings put system user_rotation 0 >/dev/null 2>&1
for i in $(seq 1 10); do
  sleep 2
  snap float_landscape_restored
  read -r RW RH <<<"$(png_size float_landscape_restored)"
  log "FLOAT_LANDSCAPE restore probe $i shot=${RW}x${RH}"
  [ "${RH:-0}" -gt "${RW:-0}" ] && break
done
adb shell settings put system accelerometer_rotation 1 >/dev/null 2>&1
shot_log float_landscape_restored
for refocus_try in 1 2 3; do
  tap_xy "$CX" $((SH / 4)); sleep 2
  read -r BN BX1 BY1 BX2 BY2 <<<"$(touchable_rects)"
  BSHOWN=$(adb shell dumpsys input_method 2>/dev/null | tr -d '\r' | grep -oE 'mInputShown=(true|false)' | head -1 | cut -d= -f2)
  log "FLOAT_CARD restored portrait try $refocus_try rects=$BN union=[$BX1 $BY1 $BX2 $BY2] screen=${SW}x${SH} shown=${BSHOWN:-unknown}"
  [ "$BSHOWN" = "true" ] && [ "${BN:-0}" -ge 1 ] && [ $((BY2 - BY1)) -gt 300 ] && break
done
snap float_landscape_restored_after; shot_log float_landscape_restored_after
# run79: baseline portrait union width was 1111 on a 1080 screen (touchable
# padding past the right edge), so BX2<=SW / width<SW could never pass.
# Judge restore against the pre-rotation baseline union instead.
# run80: also require mInputShown=true (union alone proved stale-able).
if [ "$BSHOWN" = "true" ] && [ "${RH:-0}" -gt "${RW:-0}" ] && [ "${BN:-0}" -ge 1 ] && \
   [ "$BX1" -ge -40 ] && [ "$BY1" -ge 0 ] && \
   [ "$BX2" -le $((PX2 + 40)) ] && [ "$BY2" -le $((SH + 40)) ] && \
   [ $((BX2 - BX1)) -le $((PX2 - PX1 + 40)) ] && \
   [ $((BY2 - BY1)) -gt 300 ]; then
  LAND_RESTORE_OK=1
else
  log "FLOAT_LANDSCAPE restore not proven (shot=${RW:-0}x${RH:-0} rects=$BN baseline=[$PX1 $PY1 $PX2 $PY2])"
fi
RESET_BEFORE=$(diag_count "float: reset")
if tap_settings_row "^Reset floating position and size$|^重置悬浮位置与大小$|^重置懸浮位置與大小$" "Reset floating position and size|重置悬浮位置与大小|重置懸浮位置與大小" float_reset; then
  if wait_diag_count_gt "float: reset" "$RESET_BEFORE" 30 float_reset; then RESET_OK=1; fi
fi
if set_switch "^Floating keyboard$|^悬浮键盘$|^懸浮鍵盤$" "Floating keyboard|悬浮键盘|懸浮鍵盤" false float_off2; then
  [ "$FS_CHECKED_AFTER" = "false" ] && RESTORE_OK=1
fi
snap float_run; shot_log float_run
PRIVACY_OK=1
FLOAT_LINES=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "float:" || true)
for needle in Alpha Beta com.tencent.mm; do
  if printf '%s' "$FLOAT_LINES" | grep -qw "$needle"; then PRIVACY_OK=0; log "privacy leak in float diag: $needle"; fi
done
SENTINEL_OK=0
[ "$(diag_count "logging enabled version=$EXPECT_VERSION")" -ge 1 ] && SENTINEL_OK=1
dump_stats_diag final
log "FLOAT_FLAGS sentinel=$SENTINEL_OK kb=$KB_OK default_off=$DEFAULT_OFF_OK selftest=$SELF_OK geometry=$GEOM_OK mode=$MODE_OK bucket=$BUCKET_OK touch48=$TOUCH_OK floors=$FLOOR_OK toggle=$TOGGLE_OK popup_touchable=$POPUP_OK landscape_card=$LAND_OK landscape_restore=$LAND_RESTORE_OK reset=$RESET_OK restore_off=$RESTORE_OK privacy=$PRIVACY_OK"
VERDICT_DONE=1
if [ "$SENTINEL_OK" = "1" ] && [ "$KB_OK" = "1" ] && [ "$DEFAULT_OFF_OK" = "1" ] && \
   [ "$SELF_OK" = "1" ] && [ "$GEOM_OK" = "1" ] && [ "$MODE_OK" = "1" ] && \
   [ "$BUCKET_OK" = "1" ] && [ "$TOUCH_OK" = "1" ] && [ "$FLOOR_OK" = "1" ] && \
   [ "$TOGGLE_OK" = "1" ] && [ "$POPUP_OK" = "1" ] && \
   [ "$LAND_OK" = "1" ] && [ "$LAND_RESTORE_OK" = "1" ] && \
   [ "$RESET_OK" = "1" ] && \
   [ "$RESTORE_OK" = "1" ] && [ "$PRIVACY_OK" = "1" ]; then
  log "VERDICT float: PASS (default off, geometry/mode selftest, toggle, popup touchable, landscape card, reset, restore)"
else
  log "VERDICT float: FAIL (see FLOAT_FLAGS and shots)"
fi
