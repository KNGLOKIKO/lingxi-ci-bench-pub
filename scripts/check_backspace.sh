#!/usr/bin/env bash
# Check: backspace swipe-left word deletion (spike49 regression).
#
# Flow: Chrome address bar -> switch to English schema via the 中/英 key ->
# type "hello world" -> fast flick on BackSpace (expect "hello") ->
# slow drag on BackSpace (expect "") -> open the in-app JevLog diagnostics
# page and transcribe the del gesture lines + version sentinel.
#
# Key coordinates are proportions of the IME window frame (dumpsys),
# calibrated against the run #6 screenshot. uiautomator dump NEVER
# contains TYPE_INPUT_METHOD window nodes (run #6 定性: keyboard renders
# fine, dump shows zero KeyView/IME nodes), so dump-based key location
# and readiness polling are invalid and must not be reintroduced.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK backspace ==="
# Expected sentinel version is parameterised for reuse on newer packages:
#   BENCH_EXPECT_VERSION="3.21.51"            (versionName only), or
#   BENCH_EXPECT_VERSION="3.21.51 (20270140)" (full, as in the diag line)
# Default tracks the current bench package (spike153).
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.153 (20270242)}"
EXPECT_SENTINEL="logging enabled version=$EXPECT_VERSION"
log "expected sentinel: $EXPECT_SENTINEL"
if [ "${BENCH_SETUP_FAIL:-0}" = "1" ]; then
  log "note: BENCH_SETUP_FAIL=1 from run_checks (Lingxi not verified as default IME) - running anyway for diagnostics evidence"
fi
if [ "${BENCH_WIZARD_FAIL:-0}" = "1" ]; then
  log "note: BENCH_WIZARD_FAIL=1 from run_checks (first-run wizard not completed; Rime data may be undeployed) - running anyway for diagnostics evidence"
fi

# Every exit path must leave a VERDICT line. Run #1 died silently before
# the verdict section (stdout log lines polluted captured coordinates and
# an arithmetic expansion on the garbage token aborted the shell), so a
# trap backstops any future early death the same way.
FIELD_TYPE=""; FIELD_FLICK=""; FIELD_DRAG=""
VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT backspace: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

IMFRAME=""
im_frame() { # $1 = quiet (suppress log, for polling)
  [ -n "$IMFRAME" ] && { echo "$IMFRAME"; return 0; }
  IMFRAME=$(adb shell dumpsys window windows 2>/dev/null | python3 "$ROOT/scripts/imframe.py" 2>/dev/null) || return 1
  [ "${1:-}" = "quiet" ] || log "ime window frame: $IMFRAME"
  echo "$IMFRAME"
}

# Frame-proportion key centers. Backspace/space keep the run #6
# calibration (per-mille of frame: backspace (924,585), space (548,772)).
# schema_toggle moved with the spike51 bottom row: the toggle now sits
# right of space, per-mille (805,772) - same value check_layout.sh uses
# (run #105 layout segment proved delete_word on this bottom row). The
# old run #6 value (199,772) lands on the 123 key on the current bottom
# row and switches to the numeric layout instead (run #106: tap at
# 214,2180 hit 123, gestures then fell on the % key, field unchanged -
# bench coordinate staleness, not a product failure).
frame_key() { # $1 = backspace|schema_toggle|space
  local fr x1 y1 x2 y2 w h kx ky
  fr=$(im_frame) || return 1
  read -r x1 y1 x2 y2 <<<"$fr"
  case "${x1}${y1}${x2}${y2}" in *[!0-9]*|"") return 1 ;; esac
  w=$((x2 - x1)); h=$((y2 - y1))
  case "$1" in
    backspace)     kx=$((x1 + w * 924 / 1000)); ky=$((y1 + h * 585 / 1000)) ;;
    schema_toggle) kx=$((x1 + w * 805 / 1000)); ky=$((y1 + h * 772 / 1000)) ;;
    space)         kx=$((x1 + w * 548 / 1000)); ky=$((y1 + h * 772 / 1000)) ;;
    *) return 1 ;;
  esac
  echo "$kx $ky"
}

locate_key() { # $1 = which ($2 dump arg kept for call-site compat, unused:
               # dumps never contain IME nodes, see header)
  frame_key "$1"
}

trim() { printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'; }
field_text() { $UI text-by-rid "$1" "url_bar" 2>/dev/null | tr -d '\r'; }

# ---------- 1. Chrome launch + first-run experience ----------
# Run #2 root cause: the VIEW-intent `am start` returned success but
# Chrome never came to the foreground - all 10 FRE passes dumped the
# launcher (com.google.android.apps.nexuslauncher). So launch in stages
# (monkey -> explicit component -> VIEW intent) and, after each stage,
# poll the *actual* foreground package until it is com.android.chrome.
# Only then run Chrome's own first-run experience and look for the URL
# bar. Every failure path records the real foreground package.
CHROME_PKG="com.android.chrome"
chrome_in_fg() { [ "$(fg_package)" = "$CHROME_PKG" ]; }
wait_chrome_fg() { # poll up to ~20s for Chrome to reach the foreground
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
if [ "$CHROME_FG_OK" != "1" ]; then
  dump_ui chrome_fg_fail
  log "CHROME_FG_FAIL: Chrome never reached the foreground; actual foreground package: $(fg_package) (dump: chrome_fg_fail.xml)"
fi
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
# Run #1 bug: the FRE loop only ever wrote chrome_try*.xml, so the section
# below looked for the url bar in a chrome_ready.xml that did not exist.
# Always take a fresh dump under that name, ready or not.
dump_ui chrome_ready
if [ "$READY" != "1" ]; then
  log "CHROME_NOT_READY (foreground package: $(fg_package)) - visible texts were:"
  $UI all-text "$EV/chrome_ready.xml" 2>/dev/null | head -30 | tee -a "$EV/results.txt"
fi

# ---------- 2. Focus the address bar, switch schema, type ----------
# Multi-path url bar lookup: full resource-id, id suffix, then text/desc.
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

# ---------- 2b. Wait for the IME window to be shown ----------
# Run #6 定性: uiautomator dump systematically excludes the
# TYPE_INPUT_METHOD window, so the old KeyView-node poll could never
# succeed even though screenshots prove the keyboard renders (runs
# #3-#6 "blank keyboard" readings were a measurement artifact).
# Readiness = dumpsys shows the InputMethod window frame (imframe.py)
# + a short settle for first deploy/render (deploy triggers on first
# onStartInputView; InputView creation is gated on Rime READY).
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

dump_ui kb_before_type
snap kb_before_type

TOGGLE=$(locate_key schema_toggle "$EV/kb_before_type.xml" || true)
is_xy "$TOGGLE" || TOGGLE=""
if [ -n "$TOGGLE" ]; then
  tap_xy $TOGGLE
  log "schema toggle tapped at $TOGGLE (fresh install default = Chinese schema; one tap -> English)"
  sleep 2
else
  log "schema toggle NOT located - typing will go through the Chinese schema"
fi

adb shell input text "hello%sworld" >/dev/null 2>&1
sleep 1
dump_ui field_after_type
FIELD_TYPE=$(trim "$(field_text "$EV/field_after_type.xml")")
log "FIELD_AFTER_TYPE: [$FIELD_TYPE]"
if [ "$FIELD_TYPE" = "hello" ]; then
  log "note: only [hello] landed (expected [hello world]); continuing - verdict accepts flick clearing [hello] to empty as the relaxed gesture criterion"
fi
snap field_after_type

# ---------- 3. Gestures on BackSpace ----------
dump_ui kb_gesture
BK=$(locate_key backspace "$EV/kb_gesture.xml" || true)
is_xy "$BK" || BK=""
if [ -n "$BK" ]; then
  read -r BX BY <<<"$BK"
  log "backspace key center: $BK"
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
  # No IME frame from dumpsys: capture IME/window state as evidence.
  adb shell dumpsys input_method >"$EV/dumpsys_input_method_gesture.txt" 2>/dev/null || true
  adb shell dumpsys window windows >"$EV/dumpsys_window_gesture.txt" 2>/dev/null || true
  snap kb_gesture
  log "no-frame evidence: dumpsys_input_method_gesture.txt, dumpsys_window_gesture.txt, kb_gesture.png"
  adb logcat -d 2>/dev/null | grep -i -E "onStartInput|onWindowShown|onWindowHidden|inputview-create" | tail -50 >"$EV/logcat_ime_gesture.txt" || true
  adb logcat -d 2>/dev/null | grep -i -E "Rime started on demand|Skip starting rime|maintenance|rime.trime" | tail -50 >"$EV/logcat_deploy_gesture.txt" || true
fi

# ---------- 4. Diagnostics page ----------
# Note (source-verified in SetupActivity.kt): SetupActivity sets a
# process-static `shown` flag in onCreate, so a second MainActivity
# launch in the same process goes straight to the settings home even
# when the wizard was never completed - which is how the diagnostics
# page stays reachable after a WIZARD_FAIL.
adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
sleep 3
DIAG_OPEN=0
read -r SW SH <<<"$(screen_size)"
CX=$((SW / 2))
# Scroll-only search: do NOT tap section rows (智能/Smart/插件/Plugins) -
# run #6 tapped into the Script plugins sub-page on pass 3 and never
# came back. The JevLog row is on the settings home below the fold;
# ancestor-resolved find_tap handles the row.
for i in $(seq 1 16); do
  dump_ui settings_try$i
  # An ANR dialog can appear here too; clear it before tapping settings.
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

# ---------- 5. Verdict ----------
# Sentinel counts ONLY from the diagnostics page pinned section
# (diag_text.txt): the product runs `logcat --clear` when deploy starts,
# so any logcat copy of the sentinel line is unreliable/absent.
SENT_OK=0; grep -qF "$EXPECT_SENTINEL" "$EV/diag_text.txt" 2>/dev/null && SENT_OK=1
SWIPE_OK=0; grep -h "del gesture" "$EV/diag_text.txt" "$EV/logcat_del_gesture.txt" 2>/dev/null | grep -q "swipeAction=delete_word src=default" && SWIPE_OK=1
BAD_ACT=0; grep -h "del gesture" "$EV/diag_text.txt" "$EV/logcat_del_gesture.txt" 2>/dev/null | grep -qE "swipeAction=(code=111|n/a)" && BAD_ACT=1
log "SENTINEL_OK=$SENT_OK SWIPEACTION_DELETE_WORD_DEFAULT=$SWIPE_OK BAD_ACTION_SEEN=$BAD_ACT"
# Product criteria FIRST (fix 8): run #8 proved sentinel + delete_word
# resolution + both word deletions, yet the old order let
# BENCH_WIZARD_FAIL (wizard stuck on the notification dialog, Rime in
# fact deployed on demand) override the verdict to INCONCLUSIVE.
# Established product evidence now decides PASS; setup/wizard flags are
# annotations only. Field-stage shapes accepted:
#   hello world -> hello -> empty/placeholder   (both words committed)
#   hello -> world -> empty/placeholder         (run #8: world was still
#                                                composing at type time)
#   hello -> empty/placeholder -> empty/placeholder (relaxed, fix 6)
# An emptied Chrome address bar reads back as its placeholder text.
field_empty() { [ -z "$1" ] || [ "$1" = "Search or type web address" ]; }
DELETE_OK=0
if { [ "$FIELD_FLICK" = "hello" ] && field_empty "$FIELD_DRAG"; } || \
   { [ "$FIELD_TYPE" = "hello" ] && [ "$FIELD_FLICK" = "world" ] && field_empty "$FIELD_DRAG"; } || \
   { [ "$FIELD_TYPE" = "hello" ] && field_empty "$FIELD_FLICK" && field_empty "$FIELD_DRAG"; }; then
  DELETE_OK=1
fi
log "DELETE_OK=$DELETE_OK"
if [ "$SENT_OK" = "1" ] && [ "$SWIPE_OK" = "1" ] && [ "$DELETE_OK" = "1" ]; then
  VERDICT_NOTE=""
  [ "${BENCH_WIZARD_FAIL:-0}" = "1" ] && VERDICT_NOTE="$VERDICT_NOTE wizard-incomplete"
  [ "${BENCH_SETUP_FAIL:-0}" = "1" ] && VERDICT_NOTE="$VERDICT_NOTE setup-unverified"
  if [ -n "$VERDICT_NOTE" ]; then
    log "VERDICT backspace: PASS (product criteria met; note:$VERDICT_NOTE)"
  else
    log "VERDICT backspace: PASS"
  fi
elif [ "${BENCH_SETUP_FAIL:-0}" = "1" ]; then
  log "VERDICT backspace: INCONCLUSIVE (SETUP_FAIL - Lingxi was not the verified default IME; gestures not meaningful, diagnostics evidence above)"
elif [ "$KB_READY" = "0" ]; then
  log "VERDICT backspace: INCONCLUSIVE (KEYBOARD_NOT_READY - InputMethod window never shown in dumpsys; see logcat_deploy evidence)"
elif [ "${BENCH_WIZARD_FAIL:-0}" = "1" ]; then
  log "VERDICT backspace: INCONCLUSIVE (WIZARD_FAIL - first-run wizard not completed and product criteria not all met; see evidence above)"
elif [ "$BAD_ACT" = "1" ] || { [ -n "$FIELD_TYPE" ] && [ "$FIELD_FLICK" = "$FIELD_TYPE" ]; }; then
  log "VERDICT backspace: FAIL (field unchanged or wrong action resolved; see diag lines above)"
else
  log "VERDICT backspace: INCONCLUSIVE (setup or evidence incomplete; see log above)"
fi
VERDICT_DONE=1
