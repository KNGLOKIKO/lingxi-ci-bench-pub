#!/usr/bin/env bash
# Check: spike58 offline voice full chain + spike57 selftest, on the
# spike58 package. The emulator has no real speech input, so the
# full-chain section adjudicates the silent/no-mic terminal state,
# not recognition quality (that is the Vivo real-device check).
#
# Flow (full chain FIRST, while the model is still not downloaded -
# the selftest would download it and the greyed state would be lost):
#   Chrome address bar -> keyboard -> toolbar microphone (5th of 7
#   icons) -> voice panel with model missing (greyed talk key +
#   download guidance, ~129 MB) -> tap Download -> poll READY +
#   warmup done -> tap start (tap-to-talk) -> RECORD_AUDIO system
#   dialog: tap Allow -> capture started -> silent endpoint / final
#   empty / capture error terminal line, address field stays clean.
# Then the spike57 selftest section (settings row -> sample wav
# partial/final -> selftest PASS), then the diagnostics page.
#
# Primary evidence is the JevLog asr: lines (JevLog.mark writes both
# Timber tag JevCapture -> logcat and the diag mirror; sentinel only
# counts from the pinned diag section, same rule as handwriting):
#   asr: entry greyed reason=model_not_ready state=NOT_DOWNLOADED
#   asr: model state -> DOWNLOADING id=x-asr-480ms-punct-int8 ...
#   asr: download ok size=129256649 sha256 verified extracted; model state -> READY
#   asr: warmup done ...
#   asr: permission granted / denied
#   asr: capture started ...
#   asr: session started / ready / final ... reason=endpoint|finish
#   asr: final received ... / commit len=.. / capture error ...
#   asr: selftest entry state=READY ... partial[n]=[...] final=[...]
#   asr: selftest PASS
# Selftest final tail: spike58 raised the tail flush to 1.2s of
# silence (run #26 final missed the last chars); TAIL_OK flags
# whether the final now contains the expected tail text. It is an
# independent flag and does NOT gate the verdict.
#
# Coordinates: uiautomator dump never contains IME window nodes, so
# panel taps are per-mille proportions of the IME window frame
# (dumpsys touchable region via imframe.py), same as handwriting.
# Toolbar microphone: 7 equal icons (expand/emoji/translate/layout/
# voice/AI/hide, run #9 layout evidence), 5th centre x=(4.5/7)=643
# per-mille, y=65 (expand measured x=71 y=65 in handwriting check).
# Panel geometry measured run #27 (voice_panel_greyed/ready.png):
# the wide primary button (Download / tap-to-talk) centre is
# y=450 per-mille; the secondary row centre y=626 is the
# backend-switch control at x=500 - never tap it. Candidates are
# 450 first, then harmless empty bands 540/700, each gated on
# fresh asr: logcat evidence before the next tap.
# Run #27: permission requested + Allow tapped, then 60s with no
# granted/denied/capture line and the panel gone. Desk review
# points at the product side (panel onHide cancels the pending
# permission session before the trampoline result returns), so
# this script only adds probes, no recovery tap that could mask
# it: voice: lines copied verbatim, RECORD_AUDIO grant state
# from dumpsys package after the capture poll, and a verdict
# wording that separates "callback missing" from "tap missed".
#
# Run #29 fixes (script side only; main-chain PASS criteria
# unchanged, PANEL_RESTORED/DENY_* stay record-only):
#   - Selftest row ROW_TAPPED=0: re-starting MainActivity
#     resumed the Virtual keyboard subpage left by the glide
#     check (visible texts: Horizontal candidate style ...
#     Glide typing), and the scroll search never left it.
#     Section 6/8 now back out to the settings root first
#     (marker-checked, markers logged per pass).
#   - PANEL_RESTORED=0: the single probe shot landed after the
#     panel had already closed (voice_listening.png shows the
#     panel, voice_panel_restored.png the plain keyboard).
#     Probe now at three labelled timings: permission granted,
#     capture started, capture terminal. Probe calibration on
#     run #29 shots: voice panel stdev 7-16, keyboard 34 in
#     the probe band, threshold stdev<25 separates them.
#   - Deny tail typed "gv": three blind start-candidate taps
#     landed on the plain keyboard (panel never re-opened).
#     Now: clear the field first, probe panel presence from a
#     screenshot before any start tap (re-open via mic once if
#     absent), tap start ONCE at the measured primary button,
#     then only look for the Deny dialog - no candidate loop,
#     DENY_DIALOG_SHOWN=0 recorded honestly if none appears.
#
# spike60 script round (run #28 gaps, probes only - main-chain
# PASS criteria unchanged, new flags are record-only and never
# mask or kill a product result):
#   PANEL_RESTORED: run #28 voice_listening.png showed the plain
#     keyboard, so the panel re-show after Allow had no visual
#     evidence. Now, the first time "asr: capture started" is
#     seen (before the silent terminal), snap
#     voice_panel_restored.png and probe it (pngprobe uniform
#     band below the panel controls, same region as the
#     handwriting panel probe, widened mean gate for a white
#     panel; keyboard key rows are never uniform there).
#   DENY_OK: Deny coverage evaluated as controllable ONLY as a
#     tail section after the selftest and diagnostics capture (section 8b): revoke
#     RECORD_AUDIO, re-open panel, tap start, tap Deny /
#     Don't allow, assert "asr: permission denied" + snap
#     voice_panel_denied.png. Doing it before/within the main
#     chain would poison the Allow flow (a Deny can set
#     don't-ask-again), and pm revoke may restart the IME
#     process, so it runs last, bounded, record-only: DENY_OK
#     never gates the verdict, and a failed tail section is
#     reported as a flag, not converted into a main-chain FAIL.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK voice (spike61 offline voice full chain + selftest) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.125 (20270214)}"
EXPECT_SENTINEL="logging enabled version=$EXPECT_VERSION"
log "expected sentinel: $EXPECT_SENTINEL"
if [ "${BENCH_SETUP_FAIL:-0}" = "1" ]; then
  log "note: BENCH_SETUP_FAIL=1 from run_checks - running anyway for evidence"
fi
if [ "${BENCH_WIZARD_FAIL:-0}" = "1" ]; then
  log "note: BENCH_WIZARD_FAIL=1 from run_checks - running anyway for evidence"
fi

VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT voice: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

IMFRAME=""
im_frame() { # $1 = quiet (suppress log, for polling)
  [ -n "$IMFRAME" ] && { echo "$IMFRAME"; return 0; }
  IMFRAME=$(adb shell dumpsys window windows 2>/dev/null | python3 "$ROOT/scripts/imframe.py" 2>/dev/null) || return 1
  [ "${1:-}" = "quiet" ] || log "ime window frame: $IMFRAME"
  echo "$IMFRAME"
}

# frame_pt X_PERMILLE Y_PERMILLE -> "X Y" absolute
frame_pt() {
  local fr x1 y1 x2 y2 w h
  fr=$(im_frame) || return 1
  read -r x1 y1 x2 y2 <<<"$fr"
  case "${x1}${y1}${x2}${y2}" in *[!0-9]*|"") return 1 ;; esac
  w=$((x2 - x1)); h=$((y2 - y1))
  echo "$((x1 + w * $1 / 1000)) $((y1 + h * $2 / 1000))"
}

tap_pm() { # $1=x per-mille $2=y per-mille $3=label
  local xy
  xy=$(frame_pt "$1" "$2" || true)
  if is_xy "$xy"; then
    tap_xy $xy
    log "tapped $3 at $xy (per-mille $1,$2)"
    return 0
  fi
  log "tap $3 NOT located (no IME frame)"
  return 1
}

trim() { printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'; }
field_text() { $UI text-by-rid "$1" "url_bar" 2>/dev/null | tr -d '\r'; }
shot_sha() { sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1; }
shot_size() { wc -c <"$EV/$1.png" 2>/dev/null || echo 0; }
shot_log() { log "$1 screenshot: $1.png $(shot_size "$1") bytes sha256=$(shot_sha "$1")"; }
asr_logcat() { adb logcat -d 2>/dev/null | grep -F "asr:" | tail -120; }
# asr_seen REGEX: 0 if a matching asr: line is in logcat now.
asr_seen() { asr_logcat | grep -qE "$1"; }

# Panel-restored probe (spike60, record-only): snap once capture
# has started and judge whether the voice panel (not the plain
# keyboard) is back on screen. Region/thresholds: handwriting
# panel_surface calibration (screen x 55..944, y 680..800
# per-mille; panel canvas grey stdev<25, keyboard keys stdev
# >=30), mean gate widened to 180..255 because the voice panel
# surface may render near-white. Probe output is logged either
# way; PANEL_RESTORED never gates the verdict.
PANEL_RESTORED=0
# panel_present SHOT_BASENAME: 0 if the shot reads as the voice
# panel (uniform band), 1 if it reads as the plain keyboard.
# Calibration run #29: panel stdev 7-16, keyboard 34.
panel_present() {
  local out sd mn sw0 sh0
  read -r sw0 sh0 <<<"$(screen_size)"
  out=$(python3 "$ROOT/scripts/pngprobe.py" "$EV/$1.png" \
    $((sw0 * 55 / 1000)) $((sh0 * 680 / 1000)) \
    $((sw0 * 944 / 1000)) $((sh0 * 800 / 1000)) 2>/dev/null)
  log "panel probe $1: ${out:-<failed>}"
  sd=$(printf '%s' "$out" | sed -n 's/.*stdev=\([0-9]*\).*/\1/p')
  mn=$(printf '%s' "$out" | sed -n 's/.*mean=\([0-9]*\).*/\1/p')
  [ -n "$sd" ] && [ -n "$mn" ] && [ "$sd" -lt 25 ] && [ "$mn" -ge 180 ] && [ "$mn" -le 255 ]
}
# Probe at a labelled timing (granted|capture|terminal). Each
# timing snaps its own shot; PANEL_RESTORED=1 if any timing
# reads as panel. Record-only, never gates the verdict.
probe_panel_restored() { # $1 = timing label
  local label="${1:-capture}"
  snap "voice_panel_restored_$label"
  shot_log "voice_panel_restored_$label"
  if panel_present "voice_panel_restored_$label"; then
    PANEL_RESTORED=1
    log "PANEL_RESTORED timing=$label present=1 (record-only)"
  else
    log "PANEL_RESTORED timing=$label present=0 (record-only; see voice_panel_restored_$label.png)"
  fi
  log "PANEL_RESTORED=$PANEL_RESTORED (record-only probe)"
}

read -r SW SH <<<"$(screen_size)"
CX=$((SW / 2))

# ---------- 1. Chrome launch + first-run experience ----------
# Same proven sequence as check_handwriting.sh section 1.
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
snap voice_chrome_0
FRE_TEXTS=("Use without an account" "Accept & continue" "No thanks" "Not now" "Skip" "Got it" "Later" "Done")
READY=0
for i in $(seq 1 10); do
  dump_ui voice_chrome_try$i
  if $UI find-rid "$EV/voice_chrome_try$i.xml" "url_bar" >/dev/null 2>&1 || \
     $UI find-text "$EV/voice_chrome_try$i.xml" "Search or type" >/dev/null 2>&1; then
    READY=1; log "chrome ready after $i pass(es)"; break
  fi
  tapped=0
  for t in "${FRE_TEXTS[@]}"; do
    if find_tap "$EV/voice_chrome_try$i.xml" "$t"; then
      log "chrome FRE: tapped '$t'"; tapped=1; sleep 1; break
    fi
  done
  [ "$tapped" = "0" ] && sleep 1
done
snap voice_chrome_ready
dump_ui voice_chrome_ready
if [ "$READY" != "1" ]; then
  log "CHROME_NOT_READY (foreground package: $(fg_package)) - visible texts were:"
  $UI all-text "$EV/voice_chrome_ready.xml" 2>/dev/null | head -30 | tee -a "$EV/results.txt"
fi

# ---------- 2. Focus address bar, wait for IME window ----------
XY=$($UI find-rid "$EV/voice_chrome_ready.xml" "id/url_bar" 2>/dev/null || true)
[ -z "$XY" ] && XY=$($UI find-rid "$EV/voice_chrome_ready.xml" "url_bar" 2>/dev/null || true)
[ -z "$XY" ] && XY=$($UI find-text "$EV/voice_chrome_ready.xml" "Search or type" 2>/dev/null || true)
if is_xy "$XY"; then
  tap_xy $XY
else
  log "URL_BAR_NOT_FOUND - full page dump saved as voice_chrome_ready.xml; visible texts:"
  $UI all-text "$EV/voice_chrome_ready.xml" 2>/dev/null | head -30 | tee -a "$EV/results.txt"
fi
sleep 2

KB_READY=0
KB_WAIT_S=0
# Require a real keyboard height (normal frame 964px: 1436..2400);
# a thin IME strip means the keyboard never showed (handwriting
# run #21 lesson) - re-tap the URL bar while the frame stays thin.
for _ in $(seq 1 30); do
  IMFRAME=""
  if im_frame quiet >/dev/null; then
    read -r _fx1 _fy1 _fx2 _fy2 <<<"$IMFRAME"
    case "${_fy1}${_fy2}" in *[!0-9]*|"") _fh=0 ;; *) _fh=$((_fy2 - _fy1)) ;; esac
    if [ "$_fh" -ge 600 ]; then
      KB_READY=1
      log "keyboard ready: InputMethod window frame [$IMFRAME] height=${_fh} after ${KB_WAIT_S}s"
      break
    fi
    log "keyboard strip only: frame [$IMFRAME] height=${_fh} after ${KB_WAIT_S}s - re-tapping URL bar"
    IMFRAME=""
    dump_ui voice_kb_retry
    XY=$($UI find-rid "$EV/voice_kb_retry.xml" "id/url_bar" 2>/dev/null || true)
    [ -z "$XY" ] && XY=$($UI find-rid "$EV/voice_kb_retry.xml" "url_bar" 2>/dev/null || true)
    if is_xy "$XY"; then tap_xy $XY; else log "URL_BAR_NOT_FOUND on kb retry"; fi
  fi
  sleep 2; KB_WAIT_S=$((KB_WAIT_S + 2))
done
[ "$KB_READY" = "1" ] || IMFRAME=""
if [ "$KB_READY" = "1" ]; then
  sleep 3
  log "keyboard settle: 3s after window shown (first-deploy/render margin)"
else
  log "KEYBOARD_NOT_READY: no InputMethod window frame in dumpsys after ${KB_WAIT_S}s"
  adb shell dumpsys input_method >"$EV/dumpsys_input_method_voice_notready.txt" 2>/dev/null || true
  adb shell dumpsys window windows >"$EV/dumpsys_window_voice_notready.txt" 2>/dev/null || true
fi
snap voice_keyboard_idle
shot_log voice_keyboard_idle

# Cross-check field clear (run #31: glide whole-word undo left
# [Worl] in the shared Chrome field; silent capture committed
# nothing but FIELD_CLEAN read the residue and the script
# verdict went INCONCLUSIVE on a bench artifact). Same guard
# handwriting already uses: DEL keyevents clear committed text
# and composition alike, read back before any voice tap.
# FIELD_CLEAN itself is unchanged - it still gates on the
# field after silent capture.
FIELD_CLEARED=0
dump_ui voice_field_before_clear
FIELD_BEFORE_CLEAR=$(trim "$(field_text "$EV/voice_field_before_clear.xml")")
log "FIELD_BEFORE_CLEAR: [$FIELD_BEFORE_CLEAR]"
_del_cmd=""
for _i in $(seq 1 $((${#FIELD_BEFORE_CLEAR} + 8))); do
  _del_cmd="${_del_cmd}input keyevent 67; "
done
adb shell "$_del_cmd" >/dev/null 2>&1
sleep 1
dump_ui voice_field_cleared
FIELD_AFTER_CLEAR=$(trim "$(field_text "$EV/voice_field_cleared.xml")")
log "FIELD_AFTER_CLEAR: [$FIELD_AFTER_CLEAR]"
case "$FIELD_AFTER_CLEAR" in
  ""|"Search or type web address"|"Search or type") FIELD_CLEARED=1 ;;
esac
log "FIELD_CLEARED=$FIELD_CLEARED (cross-check residue guard, run #31)"

# ---------- 3. Toolbar microphone -> voice panel (model missing) ----------
# Gate each tap on the "asr: entry greyed" logcat line (fresh
# install: model NOT_DOWNLOADED, panel open logs it). Never tap
# twice blindly once greyed is seen - a second mic tap could close
# the panel. On a warm install (model already READY) no greyed
# line exists; the panel screenshot then adjudicates and the
# ENTRY_GREYED flag stays 0 with a warm note in the verdict.
PANEL_TRIED=0
if [ "$KB_READY" = "1" ]; then
  for try in 1 2 3; do
    case $try in
      1) tap_pm 643 65 "toolbar microphone try$try" ;;
      2) tap_pm 643 58 "toolbar microphone try$try" ;;
      3) tap_pm 620 65 "toolbar microphone try$try" ;;
    esac
    PANEL_TRIED=1
    sleep 3
    if asr_seen "asr: entry greyed"; then
      log "voice panel greyed entry seen on mic try $try"
      break
    fi
    if asr_seen "asr: (warmup|backend selected)"; then
      log "voice panel open evidence (warmup/backend) on mic try $try - model already READY, not tapping mic again"
      break
    fi
    log "mic try $try: no entry-greyed line yet (tap missed, or model already READY)"
  done
fi
sleep 1
snap voice_panel_greyed
shot_log voice_panel_greyed
asr_logcat >"$EV/voice_asr_panel.txt" || true
log "--- asr lines at panel open (verbatim) ---"
grep -h "asr:" "$EV/voice_asr_panel.txt" 2>/dev/null | sort -u | tee -a "$EV/results.txt" || true
log "--- end asr lines at panel open ---"

# ---------- 4. Tap Download in panel, poll READY + warmup ----------
# Centre-column candidates, each gated on DOWNLOADING evidence.
# Once downloading starts the button is gone; stop tapping.
DL_TAPPED=0
# Skip download taps when the model is evidently already READY
# (warm install: warmup/recognizer evidence, no greyed entry) -
# centre taps would hit the talk key instead of a download button.
MODEL_WARM=0
if ! asr_seen "asr: entry greyed" && asr_seen "asr: (warmup|recognizer created)"; then
  MODEL_WARM=1
  log "model already READY at panel open (warm install) - skipping download taps"
fi
if [ "$PANEL_TRIED" = "1" ] && [ "$MODEL_WARM" = "0" ] && ! asr_seen "asr: download ok|asr: warmup done"; then
  for cand in 450 540 700; do
    tap_pm 500 "$cand" "panel Download candidate y=$cand"
    DL_TAPPED=1
    sleep 4
    if asr_seen "DOWNLOADING|asr: download"; then
      log "model download started after candidate y=$cand"
      break
    fi
    log "download candidate y=$cand: no DOWNLOADING line yet"
    snap "voice_dl_try_$cand"; shot_log "voice_dl_try_$cand"
  done
fi
snap voice_panel_downloading
shot_log voice_panel_downloading

# Poll for READY, then warmup done (recognizer build was 7.8s on
# run #26 plus 0.6s silence decode). Download cap 10 min like the
# selftest poll; after READY allow a further 90s for warmup, then
# proceed anyway (start would build the recognizer on demand) and
# let WARMUP_DONE flag the gap.
DL_WAIT_S=0
READY_SEEN_S=""
for i in $(seq 1 40); do
  if asr_seen "asr: warmup done"; then
    log "warmup done seen after ${DL_WAIT_S}s of download poll"
    break
  fi
  if [ -z "$READY_SEEN_S" ] && asr_seen "asr: download ok.*READY"; then
    READY_SEEN_S=$DL_WAIT_S
    log "model READY seen after ${DL_WAIT_S}s; waiting for warmup done"
  fi
  if [ -n "$READY_SEEN_S" ] && [ $((DL_WAIT_S - READY_SEEN_S)) -ge 90 ]; then
    log "warmup done not seen 90s after READY - proceeding to start tap anyway"
    break
  fi
  if asr_seen "asr: download failed"; then
    log "download failed line seen after ${DL_WAIT_S}s - stop polling"
    break
  fi
  sleep 15; DL_WAIT_S=$((DL_WAIT_S + 15))
  LAST_ASR=$(asr_logcat | tail -1)
  log "download poll $i (${DL_WAIT_S}s) last asr line: ${LAST_ASR:-<none yet>}"
  if [ $((i % 4)) = "0" ]; then
    snap "voice_dl_wait_$i"; shot_log "voice_dl_wait_$i"
  fi
done
snap voice_panel_ready
shot_log voice_panel_ready

# ---------- 5. Tap start, permission dialog, capture terminal ----------
# Centre-column candidates gated on capture/permission evidence.
# The RECORD_AUDIO system dialog IS dumpable (not an IME window):
# tap Allow (en + zh wordings). If permission was already granted
# no dialog appears and capture starts directly. A denied line is
# recorded, never a hang: polling below is bounded either way.
PERM_TAPPED=0
handle_permission_dialog() { # $1 = label; 0 if an Allow tap happened
  dump_ui "voice_perm_$1"
  if find_tap "$EV/voice_perm_$1.xml" "While using the app|Only this time|^Allow$|仅在使用|仅限这一次|^允许$"; then
    PERM_TAPPED=1
    log "permission dialog ($1): tapped Allow"
    return 0
  fi
  return 1
}

START_TAPPED=0
if [ "$PANEL_TRIED" = "1" ]; then
  for cand in 450 540 700; do
    if asr_seen "asr: capture started|asr: permission (requested|granted|denied)"; then
      log "capture/permission evidence already present before start candidate y=$cand - not tapping"
      break
    fi
    tap_pm 500 "$cand" "panel start candidate y=$cand"
    START_TAPPED=1
    sleep 3
    handle_permission_dialog "start$cand" || true
    sleep 2
    if asr_seen "asr: capture started|asr: permission (requested|granted|denied)"; then
      log "capture/permission evidence after start candidate y=$cand"
      break
    fi
    log "start candidate y=$cand: no capture/permission line yet"
    snap "voice_start_try_$cand"; shot_log "voice_start_try_$cand"
  done
fi
snap voice_listening
shot_log voice_listening
# Panel-restored timings (run #29 single shot was too late):
# granted = as soon as the permission grant lands, capture =
# first capture-started sighting, terminal = after the silent
# terminal. Each probed at most once.
PANEL_PROBED_GRANTED=0; PANEL_PROBED_CAPTURE=0; PANEL_PROBED_TERMINAL=0
PANEL_PROBED_GRANTED_DELAYED=0; PANEL_PROBED_CAPTURE_MID=0
if asr_seen "asr: permission granted"; then
  probe_panel_restored granted; PANEL_PROBED_GRANTED=1
fi
if asr_seen "asr: capture started"; then
  probe_panel_restored capture; PANEL_PROBED_CAPTURE=1
fi

# Bounded terminal poll: silent endpoint (rule1 2.4s no-speech),
# final empty, capture error/silenced, session blocked/cancel/
# watchdog, or permission denied. Permission dialog may also show
# late (trampoline activity) - keep offering Allow while polling.
CAPTURE_TERMINAL=""
CAP_WAIT_S=0
for i in $(seq 1 12); do
  # Panel-restored visual evidence at labelled timings, each
  # once, before the silent terminal can close the panel.
  if [ "$PANEL_PROBED_GRANTED" = "0" ] && asr_seen "asr: permission granted"; then
    probe_panel_restored granted; PANEL_PROBED_GRANTED=1
  fi
  if [ "$PANEL_PROBED_CAPTURE" = "0" ] && asr_seen "asr: capture started"; then
    probe_panel_restored capture; PANEL_PROBED_CAPTURE=1
  fi
  # Run #30: granted/capture probes both read as the plain
  # keyboard (stdev=34) and voice_listening.png was still the
  # permission dialog - the re-show, if any, lands later. Probe
  # mid-capture timings too (record-only, never gates): a delayed
  # granted probe and a capture-mid probe once polling has run
  # >=4s with capture started and no terminal yet.
  if [ "$PANEL_PROBED_GRANTED_DELAYED" = "0" ] && [ "$PANEL_PROBED_GRANTED" = "1" ]; then
    sleep 2
    probe_panel_restored granted_delayed; PANEL_PROBED_GRANTED_DELAYED=1
  fi
  if [ "$PANEL_PROBED_CAPTURE_MID" = "0" ] && [ "$CAP_WAIT_S" -ge 4 ] && \
     asr_seen "asr: capture started"; then
    probe_panel_restored capture_mid; PANEL_PROBED_CAPTURE_MID=1
  fi
  CAPTURE_TERMINAL=$(asr_logcat | grep -E "asr: (final|commit len=|capture error|capture silenced|session blocked|session cancel|watchdog|permission denied)" | tail -1)
  if [ -n "$CAPTURE_TERMINAL" ] && asr_seen "asr: capture started|asr: permission denied|asr: capture error"; then
    log "capture terminal line after ${CAP_WAIT_S}s: $CAPTURE_TERMINAL"
    break
  fi
  CAPTURE_TERMINAL=""
  handle_permission_dialog "poll$i" || true
  sleep 5; CAP_WAIT_S=$((CAP_WAIT_S + 5))
  LAST_ASR=$(asr_logcat | tail -1)
  log "capture poll $i (${CAP_WAIT_S}s) last asr line: ${LAST_ASR:-<none yet>}"
done
snap voice_capture_done
shot_log voice_capture_done
# Terminal timing: panel may legitimately be closed by now;
# recorded either way so the three timings can be compared.
if [ "$PANEL_PROBED_TERMINAL" = "0" ]; then
  probe_panel_restored terminal; PANEL_PROBED_TERMINAL=1
fi
asr_logcat >"$EV/voice_asr_capture.txt" || true
log "--- asr lines after capture (verbatim) ---"
grep -h "asr:" "$EV/voice_asr_capture.txt" 2>/dev/null | sort -u | tee -a "$EV/results.txt" || true
log "--- end asr lines after capture ---"
# Permission-callback probes (run #27): the trampoline marks
# "voice: permission dialog shown" and the system bridge marks
# "voice: RECORD_AUDIO granted/denied" - neither carries the
# asr: prefix, so copy voice: lines separately. The dumpsys
# grant state separates "Allow tap never landed" (granted=false)
# from "granted but callback swallowed" (granted=true, no
# asr: permission granted line).
adb logcat -d 2>/dev/null | grep -F "voice:" | tail -40 >"$EV/voice_voice_lines.txt" || true
log "--- voice lines after capture (verbatim) ---"
sort -u "$EV/voice_voice_lines.txt" 2>/dev/null | tee -a "$EV/results.txt" || true
log "--- end voice lines after capture ---"
adb shell dumpsys package "$PKG" 2>/dev/null | tr -d '\r' | grep -i -B1 -A1 "RECORD_AUDIO" >"$EV/voice_perm_state.txt" || true
log "--- RECORD_AUDIO grant state (dumpsys package, verbatim) ---"
cat "$EV/voice_perm_state.txt" 2>/dev/null | tee -a "$EV/results.txt" || true
log "--- end RECORD_AUDIO grant state ---"

# Field must stay clean: silence commits nothing. Placeholder text
# counts as clean; anything else is copied verbatim and flagged.
dump_ui voice_field_after_capture
FIELD_AFTER=$(trim "$(field_text "$EV/voice_field_after_capture.xml")")
log "FIELD_AFTER_CAPTURE: [$FIELD_AFTER]"
adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
sleep 1

# ---------- 6. Settings home -> tap voice selftest row ----------
# Run #29: MainActivity resumed the Virtual keyboard subpage
# (left by the glide check) and the scroll search never left
# it. Back out to the settings root first: subpage marker =
# Glide typing / Horizontal candidate style, root marker =
# Appearance / Keyboard style / JevLog. Markers logged per pass.
settings_to_root() { # $1 = label prefix
  adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  local i
  for i in 1 2 3 4 5 6; do
    dump_ui "${1}_root$i"
    if $UI find-text "$EV/${1}_root$i.xml" "Glide typing|Horizontal candidate style" >/dev/null 2>&1; then
      log "settings nav ($1) pass $i: Virtual keyboard subpage marker seen - pressing Back to root"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
      sleep 2
      continue
    fi
    if $UI find-text "$EV/${1}_root$i.xml" "Appearance|Keyboard style|View JevLog|JevLog" >/dev/null 2>&1; then
      log "settings nav ($1) pass $i: settings root marker seen"
      return 0
    fi
    log "settings nav ($1) pass $i: no root/subpage marker - visible texts:"
    $UI all-text "$EV/${1}_root$i.xml" 2>/dev/null | head -10 | tee -a "$EV/results.txt" || true
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    sleep 2
  done
  log "settings nav ($1): root not confirmed after 6 passes - continuing search anyway"
  return 1
}
settings_to_root voice_settings || true
snap voice_settings_0
ROW_TAPPED=0
for i in $(seq 1 20); do
  dump_ui voice_settings_try$i
  if anr_present "$EV/voice_settings_try$i.xml"; then
    log "LAUNCHER_ANR (voice row pass $i): ANR dialog on screen"
    save_anr_evidence "$EV/voice_settings_try$i.xml" "voice_settings_try$i"
    clear_anr "$EV/voice_settings_try$i.xml" "voice_settings_try$i" || log "LAUNCHER_ANR (voice row pass $i): dialog still present"
    sleep 1
    continue
  fi
  if $UI find-text "$EV/voice_settings_try$i.xml" "Glide typing|Horizontal candidate style" >/dev/null 2>&1; then
    log "voice row pass $i: on Virtual keyboard subpage - pressing Back to root"
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    sleep 2
    continue
  fi
  if find_tap "$EV/voice_settings_try$i.xml" "Offline voice connectivity test" || \
     find_tap "$EV/voice_settings_try$i.xml" "离线语音连通测试" || \
     find_tap "$EV/voice_settings_try$i.xml" "離線語音連通測試"; then
    ROW_TAPPED=1; log "voice selftest row tapped on pass $i"; break
  fi
  adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
  sleep 1
done
log "ROW_TAPPED: $ROW_TAPPED"
sleep 2
snap voice_after_tap
shot_log voice_after_tap
if [ "$ROW_TAPPED" != "1" ]; then
  log "VOICE_ROW_NOT_FOUND - visible texts on last settings dump:"
  $UI all-text "$EV/voice_settings_try20.xml" 2>/dev/null | head -30 | tee -a "$EV/results.txt" || true
fi

# ---------- 7. Poll logcat for selftest terminal line ----------
# Model should already be READY from the panel download, so this
# is normally decode-only; the 10 min cap also covers a retry
# download if the panel section failed to fetch the model.
TERMINAL=""
WAIT_S=0
if [ "$ROW_TAPPED" = "1" ]; then
  for i in $(seq 1 40); do
    sleep 15; WAIT_S=$((WAIT_S + 15))
    asr_logcat >"$EV/voice_asr_poll.txt"
    LAST_ASR=$(tail -1 "$EV/voice_asr_poll.txt")
    log "voice poll $i (${WAIT_S}s) last asr line: ${LAST_ASR:-<none yet>}"
    if grep -qE "asr: selftest (PASS|EMPTY|failed|aborted)|asr: download failed" "$EV/voice_asr_poll.txt"; then
      TERMINAL=$(grep -E "asr: selftest (PASS|EMPTY|failed|aborted)|asr: download failed" "$EV/voice_asr_poll.txt" | tail -1)
      log "voice terminal line after ${WAIT_S}s: $TERMINAL"
      break
    fi
    if [ $((i % 4)) = "0" ]; then
      snap "voice_wait_$i"; shot_log "voice_wait_$i"
    fi
  done
fi
snap voice_after_wait
shot_log voice_after_wait
asr_logcat >"$EV/logcat_asr.txt" || true

# ---------- 8. Diagnostics page ----------
settings_to_root voice_diag || true
DIAG_OPEN=0
for i in $(seq 1 16); do
  dump_ui voice_diag_try$i
  if anr_present "$EV/voice_diag_try$i.xml"; then
    log "LAUNCHER_ANR (diagnostics pass $i): ANR dialog on screen"
    save_anr_evidence "$EV/voice_diag_try$i.xml" "voice_diag_try$i"
    clear_anr "$EV/voice_diag_try$i.xml" "voice_diag_try$i" || log "LAUNCHER_ANR (diagnostics pass $i): dialog still present"
    sleep 1
    continue
  fi
  if $UI find-text "$EV/voice_diag_try$i.xml" "Glide typing|Horizontal candidate style" >/dev/null 2>&1; then
    log "diagnostics pass $i: on Virtual keyboard subpage - pressing Back to root"
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    sleep 2
    continue
  fi
  if find_tap "$EV/voice_diag_try$i.xml" "View JevLog \(diagnostics\)" || \
     find_tap "$EV/voice_diag_try$i.xml" "JevLog" || \
     find_tap "$EV/voice_diag_try$i.xml" "查看 JevLog"; then
    DIAG_OPEN=1; log "diagnostics row tapped on pass $i"; break
  fi
  adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
  sleep 1
done
log "DIAG_OPEN: $DIAG_OPEN"
: >"$EV/voice_diag_text.txt"
for i in 1 2 3 4 5 6; do
  sleep 1
  dump_ui voice_diag_$i
  snap voice_diag_$i
  $UI all-text "$EV/voice_diag_$i.xml" 2>/dev/null >>"$EV/voice_diag_text.txt"
  adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
done

log "--- diag asr lines (verbatim) ---"
grep -h "logging enabled" "$EV/voice_diag_text.txt" 2>/dev/null | sort -u | tee -a "$EV/results.txt" || true
grep -h "asr:" "$EV/voice_diag_text.txt" "$EV/logcat_asr.txt" 2>/dev/null | sort -u | tee -a "$EV/results.txt" || true
log "--- end diag asr lines ---"

# ---------- 8b. Deny tail section (spike60, record-only) ----------
# Runs AFTER the main chain + selftest so it cannot poison them
# (see header). Revoke RECORD_AUDIO, re-open the voice panel in
# Chrome, tap start, tap Deny / Don't allow, and record whether
# "asr: permission denied" lands plus a panel screenshot. Every
# step is bounded and best-effort: pm revoke may restart the IME
# process and the panel may not come back on this emulator, in
# which case DENY_OK stays 0 with the stage flags below as the
# evidence. DENY_OK never gates the verdict. It runs after the
# diagnostics text and logcat_asr.txt are captured, so its asr:
# lines cannot pollute the main-chain verdict flags either.
DENY_OK=0
DENY_DIALOG_SHOWN=0
DENY_TAPPED=0
DENY_PANEL_TRIED=0
log "deny tail section: revoking RECORD_AUDIO (record-only, after main chain)"
adb shell pm revoke "$PKG" android.permission.RECORD_AUDIO >/dev/null 2>&1
sleep 2
adb shell monkey -p "$CHROME_PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
wait_chrome_fg || log "deny tail: Chrome not foreground (is: $(fg_package))"
dump_ui voice_deny_chrome
XY=$($UI find-rid "$EV/voice_deny_chrome.xml" "id/url_bar" 2>/dev/null || true)
[ -z "$XY" ] && XY=$($UI find-rid "$EV/voice_deny_chrome.xml" "url_bar" 2>/dev/null || true)
if is_xy "$XY"; then tap_xy $XY; else log "deny tail: URL bar not found"; fi
sleep 2
# IME may have restarted on revoke; wait for a real keyboard frame.
DENY_KB=0
for _ in $(seq 1 15); do
  IMFRAME=""
  if im_frame quiet >/dev/null; then
    read -r _fx1 _fy1 _fx2 _fy2 <<<"$IMFRAME"
    case "${_fy1}${_fy2}" in *[!0-9]*|"") _fh=0 ;; *) _fh=$((_fy2 - _fy1)) ;; esac
    if [ "$_fh" -ge 600 ]; then DENY_KB=1; break; fi
  fi
  sleep 2
done
log "deny tail: keyboard frame ready=$DENY_KB frame=[$IMFRAME]"
DENY_PANEL_PRESENT=0
if [ "$DENY_KB" = "1" ]; then
  sleep 2
  # Run #29: three blind start-candidate taps landed on the
  # plain keyboard and typed "gv" (panel never re-opened).
  # Clear the field first, probe panel presence from a
  # screenshot before any start tap, re-open via mic once if
  # absent, and tap start exactly once at the measured primary
  # button (y=450). No candidate loop: if no Deny dialog
  # appears, DENY_DIALOG_SHOWN=0 is recorded as-is.
  dump_ui voice_deny_field_before
  DENY_FIELD_BEFORE=$(trim "$(field_text "$EV/voice_deny_field_before.xml")")
  log "deny tail: field before clear [$DENY_FIELD_BEFORE]"
  _del_cmd=""
  for _i in $(seq 1 $((${#DENY_FIELD_BEFORE} + 6))); do
    _del_cmd="${_del_cmd}input keyevent 67; "
  done
  adb shell "$_del_cmd" >/dev/null 2>&1
  sleep 1
  dump_ui voice_deny_field_cleared
  log "deny tail: field after clear [$(trim "$(field_text "$EV/voice_deny_field_cleared.xml")")]"
  tap_pm 643 65 "deny tail toolbar microphone"
  DENY_PANEL_TRIED=1
  sleep 3
  snap voice_deny_panel
  shot_log voice_deny_panel
  if panel_present voice_deny_panel; then
    DENY_PANEL_PRESENT=1
  else
    log "deny tail: panel not present after mic tap - re-opening via mic once"
    tap_pm 643 65 "deny tail toolbar microphone retry"
    sleep 3
    snap voice_deny_panel_retry
    shot_log voice_deny_panel_retry
    if panel_present voice_deny_panel_retry; then DENY_PANEL_PRESENT=1; fi
  fi
  log "DENY_PANEL_PRESENT=$DENY_PANEL_PRESENT (record-only)"
  if [ "$DENY_PANEL_PRESENT" = "1" ]; then
    # Model is READY by now, so the primary button is tap-to-talk.
    # Run #30: a single dump 3s after the start tap missed the
    # dialog (voice_panel_denied.png later showed it on screen,
    # DENY_DIALOG_SHOWN=0, Don't allow never tapped). Poll dumps
    # for up to ~30s, recognising the dialog by its texts each
    # pass, and tap Don't allow as soon as it is dumpable.
    # Still record-only: DENY_OK never gates the verdict.
    tap_pm 500 450 "deny tail panel start (single tap, measured primary button)"
    DENY_DIALOG_SEEN=0
    for deny_pass in $(seq 1 10); do
      sleep 3
      dump_ui "voice_deny_perm_pass$deny_pass"
      if $UI find-text "$EV/voice_deny_perm_pass$deny_pass.xml" "Don.t allow|record audio|While using the app|Only this time" >/dev/null 2>&1; then
        DENY_DIALOG_SEEN=1
        log "deny tail: permission dialog recognised on pass $deny_pass"
      fi
      if find_tap "$EV/voice_deny_perm_pass$deny_pass.xml" "Don.t allow|^Deny$|不允许|拒絕|拒绝"; then
        DENY_DIALOG_SHOWN=1; DENY_TAPPED=1
        log "deny tail: tapped Don't allow on pass $deny_pass"
        break
      fi
      log "deny tail: pass $deny_pass no Don't allow node yet (dialog_seen=$DENY_DIALOG_SEEN)"
      if asr_seen "asr: permission denied"; then
        log "deny tail: permission denied line already present on pass $deny_pass"
        break
      fi
    done
    if [ "$DENY_TAPPED" != "1" ]; then
      log "deny tail: Don't allow never tapped after polling (dialog_seen=${DENY_DIALOG_SEEN:-0}) - DENY_DIALOG_SHOWN=$DENY_DIALOG_SHOWN recorded"
      $UI all-text "$EV/voice_deny_perm_pass10.xml" 2>/dev/null | head -15 | tee -a "$EV/results.txt" || true
      snap voice_deny_dialog_missed; shot_log voice_deny_dialog_missed
    fi
  else
    log "deny tail: panel never present - start not tapped (avoids typing on plain keyboard)"
  fi
  for _ in $(seq 1 10); do
    asr_seen "asr: permission denied" && break
    sleep 2
  done
  if asr_seen "asr: permission denied"; then
    # Failure panel should be restored/visible, not a silent
    # return to the keyboard (record-only visual evidence).
    snap voice_deny_failed_panel; shot_log voice_deny_failed_panel
    if panel_present voice_deny_failed_panel; then
      log "DENY_FAILED_PANEL_PRESENT=1 (record-only)"
    else
      log "DENY_FAILED_PANEL_PRESENT=0 (record-only; see voice_deny_failed_panel.png)"
    fi
  fi
  dump_ui voice_deny_field_after
  log "deny tail: field after [$(trim "$(field_text "$EV/voice_deny_field_after.xml")")] (must stay clean)"
fi
snap voice_panel_denied
shot_log voice_panel_denied
asr_seen "asr: permission denied" && DENY_OK=1
log "DENY_OK=$DENY_OK DENY_DIALOG_SHOWN=$DENY_DIALOG_SHOWN DENY_TAPPED=$DENY_TAPPED DENY_PANEL_TRIED=$DENY_PANEL_TRIED DENY_DIALOG_SEEN=${DENY_DIALOG_SEEN:-0} (record-only; see voice_panel_denied.png)"
adb shell dumpsys package "$PKG" 2>/dev/null | tr -d '\r' | grep -i -B1 -A1 "RECORD_AUDIO" >"$EV/voice_perm_state_after_deny.txt" || true
log "--- RECORD_AUDIO grant state after deny tail (verbatim) ---"
cat "$EV/voice_perm_state_after_deny.txt" 2>/dev/null | tee -a "$EV/results.txt" || true
log "--- end RECORD_AUDIO grant state after deny tail ---"
adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
sleep 1

# ---------- 9. Verdict ----------
# Sentinel counts ONLY from the diagnostics page pinned section.
# asr: stage lines may come from diag text or logcat; each stage is
# reported separately so a partial flow yields a precise
# INCONCLUSIVE. An explicit product failure line (download failed /
# recognizer creation failed / selftest EMPTY|failed) is a FAIL.
# Emulator-uncertain items are never written as must-PASS: capture
# error / final empty on a silent emulator is an accepted terminal,
# but a missing capture line, a dirty field, or a backend-switch
# tap is INCONCLUSIVE with the verbatim lines above as evidence.
ASR_SRC="$EV/voice_diag_text.txt $EV/logcat_asr.txt"
SENT_OK=0; grep -qF "$EXPECT_SENTINEL" "$EV/voice_diag_text.txt" 2>/dev/null && SENT_OK=1
ENTRY_GREYED=0; grep -hq "asr: entry greyed" $ASR_SRC 2>/dev/null && ENTRY_GREYED=1
WARMUP_DONE=0; grep -hq "asr: warmup done" $ASR_SRC 2>/dev/null && WARMUP_DONE=1
PERM_REQUESTED=0; grep -hq "asr: permission requested" $ASR_SRC 2>/dev/null && PERM_REQUESTED=1
PERM_GRANTED=0; grep -hq "asr: permission granted" $ASR_SRC 2>/dev/null && PERM_GRANTED=1
PERM_DENIED=0; grep -hq "asr: permission denied" $ASR_SRC 2>/dev/null && PERM_DENIED=1
PERM_DIALOG_SHOWN=0; grep -hq "voice: permission dialog shown" "$EV/voice_voice_lines.txt" 2>/dev/null && PERM_DIALOG_SHOWN=1
PERM_STATE_GRANTED=0; grep -hq "RECORD_AUDIO: granted=true" "$EV/voice_perm_state.txt" 2>/dev/null && PERM_STATE_GRANTED=1
CAPTURE_STARTED=0; grep -hq "asr: capture started" $ASR_SRC 2>/dev/null && CAPTURE_STARTED=1
CAPTURE_TERMINAL_OK=0; [ -n "$CAPTURE_TERMINAL" ] && CAPTURE_TERMINAL_OK=1
BACKEND_SWITCHED=0; grep -hq "asr: backend selected" $ASR_SRC 2>/dev/null && BACKEND_SWITCHED=1
FIELD_CLEAN=0
case "$FIELD_AFTER" in
  ""|"Search or type web address"|"Search or type") FIELD_CLEAN=1 ;;
esac
ENTRY_OK=0; grep -hq "asr: selftest entry state=" $ASR_SRC 2>/dev/null && ENTRY_OK=1
DL_OK=0; grep -h "asr: download ok" $ASR_SRC 2>/dev/null | grep -q "READY" && DL_OK=1
# Model may already be READY if this check re-runs on a warm install.
[ "$DL_OK" = "0" ] && grep -hq "asr: selftest entry state=READY" $ASR_SRC 2>/dev/null && DL_OK=1
BIND_OK=0; grep -hq "asr: voice process connected" $ASR_SRC 2>/dev/null && BIND_OK=1
REC_OK=0; grep -hq "asr: recognizer created" $ASR_SRC 2>/dev/null && REC_OK=1
PARTIAL_COUNT=$(grep -h "asr: partial\[" $ASR_SRC 2>/dev/null | sort -u | grep -c "asr: partial" || true)
FINAL_LINE=$(grep -h "asr: final=\[" $ASR_SRC 2>/dev/null | tail -1)
FINAL_OK=0; printf '%s' "$FINAL_LINE" | grep -qv "asr: final=\[\]" && [ -n "$FINAL_LINE" ] && FINAL_OK=1
# Spike58 tail-flush check (independent flag, not a verdict gate):
# run #26 final ended before the last chars; 1.2s tail silence
# should now carry the tail text into the final.
TAIL_OK=0; printf '%s' "$FINAL_LINE" | grep -q "意思啊" && TAIL_OK=1
SELFTEST_PASS=0; grep -hq "asr: selftest PASS" $ASR_SRC 2>/dev/null && SELFTEST_PASS=1
FAIL_LINE=$(grep -hE "asr: (download failed|recognizer creation failed|selftest (EMPTY|failed|aborted)|model load failed)" $ASR_SRC 2>/dev/null | tail -1)
SHOTS_OK=1
for s in voice_panel_greyed voice_panel_ready voice_capture_done voice_after_tap voice_after_wait; do
  [ "$(shot_size "$s")" -gt 10000 ] 2>/dev/null || SHOTS_OK=0
done
log "FIELD_CLEARED=${FIELD_CLEARED:-0} FIELD_BEFORE_CLEAR=[${FIELD_BEFORE_CLEAR:-}] (cross-check residue guard)"
log "KB_READY=$KB_READY PANEL_TRIED=$PANEL_TRIED ENTRY_GREYED=$ENTRY_GREYED DL_TAPPED=$DL_TAPPED DOWNLOAD_READY=$DL_OK WARMUP_DONE=$WARMUP_DONE START_TAPPED=$START_TAPPED PERM_TAPPED=$PERM_TAPPED PERM_REQUESTED=$PERM_REQUESTED PERM_DIALOG_SHOWN=$PERM_DIALOG_SHOWN PERM_STATE_GRANTED=$PERM_STATE_GRANTED PERM_GRANTED=$PERM_GRANTED PERM_DENIED=$PERM_DENIED CAPTURE_STARTED=$CAPTURE_STARTED CAPTURE_TERMINAL_OK=$CAPTURE_TERMINAL_OK FIELD_CLEAN=$FIELD_CLEAN BACKEND_SWITCHED=$BACKEND_SWITCHED"
log "PANEL_RESTORED=$PANEL_RESTORED DENY_OK=$DENY_OK DENY_TAPPED=$DENY_TAPPED DENY_DIALOG_SHOWN=$DENY_DIALOG_SHOWN DENY_PANEL_PRESENT=${DENY_PANEL_PRESENT:-0} (record-only probes, not verdict gates)"
log "ROW_TAPPED=$ROW_TAPPED SENTINEL_OK=$SENT_OK ENTRY_OK=$ENTRY_OK BIND_OK=$BIND_OK RECOGNIZER_OK=$REC_OK PARTIAL_COUNT=$PARTIAL_COUNT FINAL_OK=$FINAL_OK TAIL_OK=$TAIL_OK SELFTEST_PASS=$SELFTEST_PASS SHOTS_OK=$SHOTS_OK DL_WAIT_S=$DL_WAIT_S CAP_WAIT_S=$CAP_WAIT_S WAIT_S=$WAIT_S"
log "capture terminal line: ${CAPTURE_TERMINAL:-<none>}"
log "final line: ${FINAL_LINE:-<none>}"
log "fail line: ${FAIL_LINE:-<none>}"
# Greyed entry is required on a fresh install; on a warm install
# (model already READY, no download this run) its absence is
# expected and noted instead of failing the chain.
GREYED_OK=$ENTRY_GREYED
WARM_NOTE=""
if [ "$ENTRY_GREYED" = "0" ] && [ "$DL_TAPPED" = "0" ] && [ "$WARMUP_DONE" = "1" ]; then
  GREYED_OK=1
  WARM_NOTE=" warm-install-no-greyed"
fi
if [ "$SENT_OK" = "1" ] && [ "$GREYED_OK" = "1" ] && [ "$DL_OK" = "1" ] && \
   [ "$WARMUP_DONE" = "1" ] && [ "$CAPTURE_STARTED" = "1" ] && \
   [ "$CAPTURE_TERMINAL_OK" = "1" ] && [ "$FIELD_CLEAN" = "1" ] && \
   [ "$ROW_TAPPED" = "1" ] && [ "$BIND_OK" = "1" ] && [ "$REC_OK" = "1" ] && \
   [ "$FINAL_OK" = "1" ] && [ "$SELFTEST_PASS" = "1" ] && [ "$SHOTS_OK" = "1" ]; then
  VERDICT_NOTE="$WARM_NOTE"
  [ "$TAIL_OK" = "0" ] && VERDICT_NOTE="$VERDICT_NOTE tail-text-missing"
  [ "$PANEL_RESTORED" = "0" ] && VERDICT_NOTE="$VERDICT_NOTE panel-restored-unproven"
  [ "$DENY_OK" = "0" ] && VERDICT_NOTE="$VERDICT_NOTE deny-unproven"
  [ "${BENCH_WIZARD_FAIL:-0}" = "1" ] && VERDICT_NOTE="$VERDICT_NOTE wizard-incomplete"
  [ "${BENCH_SETUP_FAIL:-0}" = "1" ] && VERDICT_NOTE="$VERDICT_NOTE setup-unverified"
  log "VERDICT voice: PASS (greyed entry, model READY, warmup done, capture started + silent terminal, field clean, selftest PASS partials=$PARTIAL_COUNT tail_ok=$TAIL_OK${VERDICT_NOTE:+; note:$VERDICT_NOTE})"
elif [ -n "$FAIL_LINE" ] && { [ "$ROW_TAPPED" = "1" ] || [ "$DL_TAPPED" = "1" ]; }; then
  log "VERDICT voice: FAIL (product failure line: $FAIL_LINE)"
elif [ "$KB_READY" = "0" ]; then
  log "VERDICT voice: INCONCLUSIVE (keyboard never ready; see voice_keyboard_idle.png and dumpsys dumps)"
elif [ "$ENTRY_GREYED" = "0" ] && [ "$GREYED_OK" = "0" ]; then
  log "VERDICT voice: INCONCLUSIVE (no entry-greyed line - mic tap missed or panel layout differs; see voice_panel_greyed.png and asr lines at panel open)"
elif [ "$DL_OK" = "0" ]; then
  log "VERDICT voice: INCONCLUSIVE (model not READY after panel download taps; see voice_dl_try_*.png / voice_panel_downloading.png)"
elif [ "$CAPTURE_STARTED" = "0" ] && [ "$PERM_REQUESTED" = "1" ] && \
     [ "$PERM_TAPPED" = "1" ] && [ "$PERM_GRANTED" = "0" ] && [ "$PERM_DENIED" = "0" ]; then
  log "VERDICT voice: INCONCLUSIVE (permission requested + Allow tapped but no granted/denied/capture callback within ${CAP_WAIT_S}s poll, dialog_shown=$PERM_DIALOG_SHOWN record_audio_state_granted=$PERM_STATE_GRANTED backend_switched=$BACKEND_SWITCHED; see voice_perm_*.xml, voice: lines and grant state above, voice_listening.png)"
elif [ "$CAPTURE_STARTED" = "0" ]; then
  log "VERDICT voice: INCONCLUSIVE (no capture started - start tap missed, permission denied=$PERM_DENIED, backend_switched=$BACKEND_SWITCHED; see voice_start_try_*.png / voice_listening.png)"
elif [ "$CAPTURE_TERMINAL_OK" = "0" ]; then
  log "VERDICT voice: INCONCLUSIVE (capture started but no terminal line within ${CAP_WAIT_S}s; see voice_capture_done.png and asr lines after capture)"
elif [ "$FIELD_CLEAN" = "0" ]; then
  log "VERDICT voice: INCONCLUSIVE (field not clean after silent capture: [$FIELD_AFTER]; adjudicate voice_capture_done.png)"
elif [ "$ROW_TAPPED" = "0" ]; then
  log "VERDICT voice: INCONCLUSIVE (voice selftest row not found/tapped in settings; see voice_settings_try*.xml)"
elif [ -z "$TERMINAL" ]; then
  log "VERDICT voice: INCONCLUSIVE (no terminal selftest line within ${WAIT_S}s; see voice poll lines and voice_wait_*.png)"
else
  log "VERDICT voice: INCONCLUSIVE (flow partial: sentinel=$SENT_OK greyed=$ENTRY_GREYED download=$DL_OK warmup=$WARMUP_DONE capture=$CAPTURE_STARTED terminal=$CAPTURE_TERMINAL_OK field_clean=$FIELD_CLEAN bind=$BIND_OK recognizer=$REC_OK final_ok=$FINAL_OK tail_ok=$TAIL_OK selftest_pass=$SELFTEST_PASS shots=$SHOTS_OK; see asr diag lines)"
fi
VERDICT_DONE=1
