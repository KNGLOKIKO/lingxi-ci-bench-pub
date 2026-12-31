#!/usr/bin/env bash
# Check: spike51 keyboard layout (7-icon toolbar, iconised function keys,
# new bottom row) + backspace swipe-left regression on the new geometry.
#
# Flow: Chrome address bar -> screenshot idle (Chinese) -> tap 中/英 ->
# screenshot English -> tap toolbar expand (leftmost icon) -> screenshot
# expanded grid -> tap grid back button -> type "hello world" -> fast
# flick + slow drag on BackSpace -> diagnostics page sentinel (3.21.51).
#
# Visual layout correctness is adjudicated from the screenshots by the
# reader; this script's PASS means the flow executed and the evidence
# (screenshots + sentinel + delete_word stages) is complete.
#
# Key coordinates are per-mille proportions of the IME window frame
# (dumpsys touchable region). uiautomator dump NEVER contains
# TYPE_INPUT_METHOD window nodes (run #6 定性), so dump-based key
# location/readiness is invalid; judge by screenshots + frame only.
#
# Coordinate derivation (spike51 jevglass qwerty + run #6/#8 frame
# (0,1436,1080,2400), keyboard height/row count unchanged from spike49,
# so row-centre y proportions carry over: backspace row 585, bottom
# row 772):
#   bottom row widths 符/123/,/space/./中英/Return = 13/13/10/28/10/13/13
#   (sum 100) -> 中/英 spans 74..87, centre x=805 per-mille. This is the
#   big move vs spike49 (toggle was 2nd from left, x=199).
#   backspace row Shift(15) + z..m(7x10) + BackSpace(15): BackSpace
#   spans 85..100, centre x=925 per-mille (run #8 measured 997px on a
#   1080 frame = 923 per-mille; 925 reproduces it within 2px).
#   toolbar: 7 equal-width icons, expand is leftmost, centre x=71
#   per-mille (0.5/7); toolbar centre y=65 per-mille (run #8 screenshot
#   icon centre ~1500px, frame top 1436, height 964).
#   grid back button: TabUi back button is a 46dp square at the bar's
#   left edge (candidate_view_height 34 + comment_height 12), centre
#   x=56, y=65 per-mille.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK layout (spike54) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.153 (20270242)}"
EXPECT_SENTINEL="logging enabled version=$EXPECT_VERSION"
log "expected sentinel: $EXPECT_SENTINEL"
if [ "${BENCH_SETUP_FAIL:-0}" = "1" ]; then
  log "note: BENCH_SETUP_FAIL=1 from run_checks - running anyway for evidence"
fi
if [ "${BENCH_WIZARD_FAIL:-0}" = "1" ]; then
  log "note: BENCH_WIZARD_FAIL=1 from run_checks - running anyway for evidence"
fi

FIELD_TYPE=""; FIELD_FLICK=""; FIELD_DRAG=""
VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT layout: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

IMFRAME=""
im_frame() { # $1 = quiet (suppress log, for polling)
  [ -n "$IMFRAME" ] && { echo "$IMFRAME"; return 0; }
  IMFRAME=$(adb shell dumpsys window windows 2>/dev/null | python3 "$ROOT/scripts/imframe.py" 2>/dev/null) || return 1
  [ "${1:-}" = "quiet" ] || log "ime window frame: $IMFRAME"
  echo "$IMFRAME"
}

frame_key() { # $1 = toolbar_expand|grid_back|schema_toggle|backspace|space
  local fr x1 y1 x2 y2 w h kx ky
  fr=$(im_frame) || return 1
  read -r x1 y1 x2 y2 <<<"$fr"
  case "${x1}${y1}${x2}${y2}" in *[!0-9]*|"") return 1 ;; esac
  w=$((x2 - x1)); h=$((y2 - y1))
  case "$1" in
    toolbar_expand) kx=$((x1 + w * 71 / 1000));  ky=$((y1 + h * 65 / 1000)) ;;
    grid_back)      kx=$((x1 + w * 56 / 1000));  ky=$((y1 + h * 65 / 1000)) ;;
    schema_toggle)  kx=$((x1 + w * 805 / 1000)); ky=$((y1 + h * 772 / 1000)) ;;
    backspace)      kx=$((x1 + w * 925 / 1000)); ky=$((y1 + h * 585 / 1000)) ;;
    space)          kx=$((x1 + w * 500 / 1000)); ky=$((y1 + h * 772 / 1000)) ;;
    *) return 1 ;;
  esac
  echo "$kx $ky"
}

trim() { printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'; }
field_text() { $UI text-by-rid "$1" "url_bar" 2>/dev/null | tr -d '\r'; }
shot_sha() { sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1; }
shot_size() { wc -c <"$EV/$1.png" 2>/dev/null || echo 0; }

# ---------- 1. Chrome launch + first-run experience ----------
CHROME_PKG="com.android.chrome"
chrome_in_fg() { [ "$(fg_package)" = "$CHROME_PKG" ]; }
wait_chrome_fg() {
  local i
  for i in $(seq 1 10); do
    chrome_in_fg && return 0
    sleep 2
  done
  return 1
}
CHROME_FG_OK=0
log "chrome launch attempt 1/3: monkey LAUNCHER"
adb shell monkey -p "$CHROME_PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
if wait_chrome_fg; then CHROME_FG_OK=1; fi
if [ "$CHROME_FG_OK" != "1" ]; then
  log "chrome launch attempt 2/3: explicit component (foreground is: $(fg_package))"
  adb shell am start -n "$CHROME_PKG/com.google.android.apps.chrome.Main" >/dev/null 2>&1
  if wait_chrome_fg; then CHROME_FG_OK=1; fi
fi
if [ "$CHROME_FG_OK" != "1" ]; then
  log "chrome launch attempt 3/3: VIEW intent about:blank (foreground is: $(fg_package))"
  adb shell am start -a android.intent.action.VIEW -d "about:blank" \
    -n "$CHROME_PKG/com.google.android.apps.chrome.Main" >/dev/null 2>&1
  if wait_chrome_fg; then CHROME_FG_OK=1; fi
fi
log "CHROME_FG: ok=$CHROME_FG_OK foreground_package=$(fg_package)"
snap chrome_0
FRE_TEXTS=("Use without an account" "Accept & continue" "No thanks" "Not now" "Skip" "Got it" "Later" "Done")
READY=0
for i in $(seq 1 10); do
  dump_ui chrome_try$i
  if $UI find-rid "$EV/chrome_try$i.xml" "url_bar" >/dev/null 2>&1 || \
     $UI find-text "$EV/chrome_try$i.xml" "Search or type" >/dev/null 2>&1; then
    READY=1; log "chrome ready after $i pass(es)"; break
  fi
  tapped=0
  for t in "${FRE_TEXTS[@]}"; do
    if find_tap "$EV/chrome_try$i.xml" "$t"; then
      log "chrome FRE: tapped '$t'"; tapped=1; sleep 1; break
    fi
  done
  [ "$tapped" = "0" ] && sleep 1
done
snap chrome_ready
dump_ui chrome_ready
if [ "$READY" != "1" ]; then
  log "CHROME_NOT_READY (foreground package: $(fg_package)) - visible texts were:"
  $UI all-text "$EV/chrome_ready.xml" 2>/dev/null | head -30 | tee -a "$EV/results.txt"
fi

# ---------- 2. Focus address bar, wait for IME window ----------
XY=$($UI find-rid "$EV/chrome_ready.xml" "id/url_bar" 2>/dev/null || true)
[ -z "$XY" ] && XY=$($UI find-rid "$EV/chrome_ready.xml" "url_bar" 2>/dev/null || true)
[ -z "$XY" ] && XY=$($UI find-text "$EV/chrome_ready.xml" "Search or type" 2>/dev/null || true)
if is_xy "$XY"; then
  tap_xy $XY
else
  log "URL_BAR_NOT_FOUND - full page dump saved as chrome_ready.xml; visible texts:"
  $UI all-text "$EV/chrome_ready.xml" 2>/dev/null | head -30 | tee -a "$EV/results.txt"
fi
sleep 2

KB_READY=0
KB_WAIT_S=0
for _ in $(seq 1 30); do
  IMFRAME=""
  if im_frame quiet >/dev/null; then
    KB_READY=1
    log "keyboard ready: InputMethod window frame [$IMFRAME] after ${KB_WAIT_S}s"
    break
  fi
  sleep 2; KB_WAIT_S=$((KB_WAIT_S + 2))
done
if [ "$KB_READY" = "1" ]; then
  sleep 3
  log "keyboard settle: 3s after window shown (first-deploy/render margin)"
else
  log "KEYBOARD_NOT_READY: no InputMethod window frame in dumpsys after ${KB_WAIT_S}s"
  adb shell dumpsys input_method >"$EV/dumpsys_input_method_notready.txt" 2>/dev/null || true
  adb shell dumpsys window windows >"$EV/dumpsys_window_notready.txt" 2>/dev/null || true
  adb logcat -d 2>/dev/null | grep -i -E "Rime started on demand|Skip starting rime|maintenance|rime.trime" | tail -50 >"$EV/logcat_deploy_notready.txt" || true
fi

# ---------- 3. Layout screenshots: idle zh -> English -> grid ----------
dump_ui layout_idle_zh
snap layout_idle_zh
log "layout idle (zh) screenshot: layout_idle_zh.png $(shot_size layout_idle_zh) bytes sha256=$(shot_sha layout_idle_zh)"

TOGGLE=$(frame_key schema_toggle || true)
is_xy "$TOGGLE" || TOGGLE=""
if [ -n "$TOGGLE" ]; then
  tap_xy $TOGGLE
  log "schema toggle tapped at $TOGGLE (spike51 bottom row: toggle centre x=805 per-mille; fresh install Chinese -> English)"
  sleep 2
else
  log "schema toggle NOT located - typing will go through the Chinese schema"
fi
dump_ui layout_english
snap layout_english
log "layout English screenshot: layout_english.png $(shot_size layout_english) bytes sha256=$(shot_sha layout_english)"

EXPAND=$(frame_key toolbar_expand || true)
is_xy "$EXPAND" || EXPAND=""
if [ -n "$EXPAND" ]; then
  tap_xy $EXPAND
  log "toolbar expand tapped at $EXPAND (leftmost of 7 icons)"
  sleep 2
else
  log "toolbar expand NOT located"
fi
dump_ui layout_grid
snap layout_grid
log "layout grid screenshot: layout_grid.png $(shot_size layout_grid) bytes sha256=$(shot_sha layout_grid)"
if [ -n "$(shot_sha layout_grid)" ] && [ "$(shot_sha layout_grid)" != "$(shot_sha layout_english)" ]; then
  log "GRID_SCREEN_CHANGED=1 (grid screenshot differs from English idle)"
else
  log "GRID_SCREEN_CHANGED=0 (grid screenshot identical to English idle - expand may have missed)"
fi

GRID_BACK=$(frame_key grid_back || true)
is_xy "$GRID_BACK" || GRID_BACK=""
if [ -n "$GRID_BACK" ]; then
  tap_xy $GRID_BACK
  log "grid back tapped at $GRID_BACK"
  sleep 2
fi
dump_ui layout_after_grid
snap layout_after_grid
log "layout after-grid screenshot: layout_after_grid.png $(shot_size layout_after_grid) bytes sha256=$(shot_sha layout_after_grid)"

# ---------- 4. Backspace regression on the new geometry ----------
adb shell input text "hello%sworld" >/dev/null 2>&1
sleep 1
dump_ui field_after_type
FIELD_TYPE=$(trim "$(field_text "$EV/field_after_type.xml")")
log "FIELD_AFTER_TYPE: [$FIELD_TYPE]"
snap field_after_type

BK=$(frame_key backspace || true)
is_xy "$BK" || BK=""
if [ -n "$BK" ]; then
  read -r BX BY <<<"$BK"
  log "backspace key center: $BK (spike51 row geometry x=925 per-mille)"
  adb shell input swipe "$BX" "$BY" "$((BX - 320))" "$BY" 120 >/dev/null 2>&1
  sleep 1
  dump_ui field_after_flick
  FIELD_FLICK=$(trim "$(field_text "$EV/field_after_flick.xml")")
  log "FIELD_AFTER_FLICK (320px/120ms): [$FIELD_FLICK]"
  snap field_after_flick

  adb shell input swipe "$BX" "$BY" "$((BX - 340))" "$BY" 1200 >/dev/null 2>&1
  sleep 1
  dump_ui field_after_drag
  FIELD_DRAG=$(trim "$(field_text "$EV/field_after_drag.xml")")
  log "FIELD_AFTER_DRAG (340px/1200ms): [$FIELD_DRAG]"
  snap field_after_drag
else
  log "BACKSPACE KEY NOT LOCATED - gestures skipped"
  adb shell dumpsys input_method >"$EV/dumpsys_input_method_gesture.txt" 2>/dev/null || true
  adb shell dumpsys window windows >"$EV/dumpsys_window_gesture.txt" 2>/dev/null || true
  snap kb_gesture
fi

# ---------- 5. Diagnostics page ----------
adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
sleep 3
DIAG_OPEN=0
read -r SW SH <<<"$(screen_size)"
CX=$((SW / 2))
for i in $(seq 1 16); do
  dump_ui settings_try$i
  if anr_present "$EV/settings_try$i.xml"; then
    log "LAUNCHER_ANR (diagnostics pass $i): ANR dialog on screen"
    save_anr_evidence "$EV/settings_try$i.xml" "settings_try$i"
    clear_anr "$EV/settings_try$i.xml" "settings_try$i" || log "LAUNCHER_ANR (diagnostics pass $i): dialog still present"
    sleep 1
    continue
  fi
  if find_tap "$EV/settings_try$i.xml" "View JevLog \(diagnostics\)" || \
     find_tap "$EV/settings_try$i.xml" "JevLog" || \
     find_tap "$EV/settings_try$i.xml" "查看 JevLog"; then
    DIAG_OPEN=1; log "diagnostics row tapped on pass $i"; break
  fi
  adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
  sleep 1
done
log "DIAG_OPEN: $DIAG_OPEN"
: >"$EV/diag_text.txt"
for i in 1 2 3; do
  sleep 1
  dump_ui diag_$i
  snap diag_$i
  $UI all-text "$EV/diag_$i.xml" 2>/dev/null >>"$EV/diag_text.txt"
  adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
done
adb logcat -d 2>/dev/null | grep -i "del gesture" | tail -20 >"$EV/logcat_del_gesture.txt" || true

log "--- diag lines (verbatim) ---"
grep -h "logging enabled" "$EV/diag_text.txt" 2>/dev/null | sort -u | tee -a "$EV/results.txt" || true
grep -h "del gesture" "$EV/diag_text.txt" "$EV/logcat_del_gesture.txt" 2>/dev/null | sort -u | tee -a "$EV/results.txt" || true
log "--- end diag lines ---"

# ---------- 6. Verdict ----------
# Sentinel counts ONLY from the diagnostics page pinned section
# (diag_text.txt): the product clears logcat when deploy starts.
# Product criteria first (fix 8): setup/wizard flags are annotations.
SENT_OK=0; grep -qF "$EXPECT_SENTINEL" "$EV/diag_text.txt" 2>/dev/null && SENT_OK=1
SWIPE_OK=0; grep -h "del gesture" "$EV/diag_text.txt" "$EV/logcat_del_gesture.txt" 2>/dev/null | grep -q "swipeAction=delete_word src=default" && SWIPE_OK=1
BAD_ACT=0; grep -h "del gesture" "$EV/diag_text.txt" "$EV/logcat_del_gesture.txt" 2>/dev/null | grep -qE "swipeAction=(code=111|n/a)" && BAD_ACT=1
field_empty() { [ -z "$1" ] || [ "$1" = "Search or type web address" ]; }
DELETE_OK=0
if { [ "$FIELD_FLICK" = "hello" ] && field_empty "$FIELD_DRAG"; } || \
   { [ "$FIELD_TYPE" = "hello" ] && [ "$FIELD_FLICK" = "world" ] && field_empty "$FIELD_DRAG"; } || \
   { [ "$FIELD_TYPE" = "hello" ] && field_empty "$FIELD_FLICK" && field_empty "$FIELD_DRAG"; }; then
  DELETE_OK=1
fi
SHOTS_OK=1
for s in layout_idle_zh layout_english layout_grid layout_after_grid; do
  [ "$(shot_size "$s")" -gt 10000 ] 2>/dev/null || SHOTS_OK=0
done
log "SENTINEL_OK=$SENT_OK SWIPEACTION_DELETE_WORD_DEFAULT=$SWIPE_OK BAD_ACTION_SEEN=$BAD_ACT DELETE_OK=$DELETE_OK SHOTS_OK=$SHOTS_OK"
if [ "$KB_READY" = "1" ] && [ "$SENT_OK" = "1" ] && [ "$SWIPE_OK" = "1" ] && [ "$DELETE_OK" = "1" ] && [ "$SHOTS_OK" = "1" ]; then
  VERDICT_NOTE=""
  [ "${BENCH_WIZARD_FAIL:-0}" = "1" ] && VERDICT_NOTE="$VERDICT_NOTE wizard-incomplete"
  [ "${BENCH_SETUP_FAIL:-0}" = "1" ] && VERDICT_NOTE="$VERDICT_NOTE setup-unverified"
  log "VERDICT layout: PASS (flow + evidence complete; visual adjudication from layout_*.png screenshots${VERDICT_NOTE:+; note:$VERDICT_NOTE})"
elif [ "$KB_READY" = "0" ]; then
  log "VERDICT layout: INCONCLUSIVE (KEYBOARD_NOT_READY - InputMethod window never shown in dumpsys; see logcat_deploy evidence)"
elif [ "$BAD_ACT" = "1" ] || { [ -n "$FIELD_TYPE" ] && [ "$FIELD_FLICK" = "$FIELD_TYPE" ]; }; then
  log "VERDICT layout: FAIL (field unchanged or wrong action resolved; see diag lines and screenshots above)"
else
  log "VERDICT layout: INCONCLUSIVE (setup or evidence incomplete; see log and screenshots above)"
fi
VERDICT_DONE=1
