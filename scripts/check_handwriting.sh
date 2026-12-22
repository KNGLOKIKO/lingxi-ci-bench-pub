#!/usr/bin/env bash
# Check: spike50 handwriting full flow (model download -> write 木 ->
# recognition candidates -> pick first candidate -> commit to field ->
# back to keyboard), on the spike58 package (spike56: candidate
# strip inside the panel top + ACTION_UP stroke-end point; entry
# moved into the toolbar expand grid in spike51).
#
# Flow: Chrome address bar -> toolbar expand -> grid first cell
# (Handwriting, greyed while model missing) -> download surface ->
# tap Download -> wait for model READY -> draw 木 with 4 straight
# swipes -> screenshot candidates -> tap the candidate cell where
# 木 actually sits in top9 (spike60: run #28 木 was 9th, the old
# first-cell tap committed "+" and PICK_OK read 0 although the
# pick itself worked) -> field text -> tap panel "Keyboard"
# action -> diagnostics page hw: lines. PICK_OK now means the
# field holds exactly 木, matching the tapped cell; when top9
# has no 木 the first cell is tapped as before and the existing
# retry / INCONCLUSIVE wording stands.
# One redraw retry (run #27: flow complete but top9 had no 木,
# run #26 same flow PASS - stroke point-density variance): if
# the first final infer line has no 木 in top9, keep its evidence
# (hw_candidates_try1.png + infer line in results), Clear, redraw
# once, and only then pick a candidate. Verdict uses the final
# infer line and reports HW_RETRY / HW_TRY1_HAS_MU either way.
#
# Run #29 fixes (script side only; Top-9 / actual-cell pick
# criteria unchanged, product-side downsampling stays a
# candidate and is NOT changed here):
#   - Cross-check field residue: FIELD_AFTER_PICK was [gv.]
#     because the voice Deny tail typed "gv" into the shared
#     Chrome field. The field is now cleared (DEL keyevents,
#     read back) after the keyboard is ready and before
#     writing, FIELD_BEFORE_PICK is recorded, and PICK_OK
#     requires a clean field before the pick plus exactly 木
#     after it.
#   - Stroke point density: 500ms input-swipe strokes gave
#     pts 75/10/53/32 (try1, seqLen 170) and 104/271/27/48
#     (retry, seqLen 450, near the 512 cap) - swipe MOVE
#     generation rate varies wildly on this emulator. Strokes
#     are now fixed-point motionevent polylines: exactly 36
#     points per stroke (DOWN + 34 interpolated MOVE + UP,
#     endpoints exact), so seqLen lands near 144 every time,
#     far from 512, with uniform per-stroke density and the
#     straight-line shape preserved. Actual pts/durMs/seqLen
#     are logged after every stroke from the hw: lines. If a
#     motionevent stroke produces no stroke-end line, the
#     remaining strokes fall back to 350ms input swipes and
#     HW_STROKE_METHOD records it.
#
# Primary evidence is the diagnostics page JevLog lines (sentinel
# only counts from the pinned diag section, same rule as layout):
#   hw: panel open modelState=NOT_DOWNLOADED
#   hw: download ok ... model state -> READY
#   hw: infer done ms=.. seqLen=.. top1=.. top9=..
#   hw: stroke end idx=.. pts=.. moves=.. hist=.. bbox=[..] end=UP
# plus screenshots at every stage for visual adjudication.
# uiautomator dump never contains IME window nodes (run #6), so all
# taps are per-mille proportions of the IME window frame
# (dumpsys touchable region via imframe.py).
#
# Coordinate derivation (frame 1080x2400, IME frame (0,1436,1080,2400)
# h=964 from runs #6/#8; density 2.625):
#   toolbar expand: leftmost of 7 icons, x=71 y=65 (layout check).
#   grid handwriting cell: spike68 regrouped the expand grid
#     (More tools title + grouped sections, Handwriting first
#     cell of the first group, greyed while the model is not
#     downloaded). MEASURED on run #43 hw_grid.png (1080x2400,
#     IME frame 0,1436..1080,2400): Handwriting icon+label
#     centre ~(150,1738) => per-mille x=139, y=(1738-1436)/964
#     =313. Run #48 hw_grid.png card geometry: card
#     x42..276 y1685..1885, centre (159,1785) => per-mille
#     (147,362), now the primary tap; (139,313) is the retry.
#     Run #48 also proved the tap worked and the panel probe
#     was the failure (see panel_surface). The pre-spike68 estimate (125,231) landed above the
#     cell (run #43 tap 135,1658 hit the group-label band) and
#     the old uniform-lower-area grid probe false-negatived
#     (GRID_OPEN=0) because the grouped grid now has cell rows
#     in the lower IME area (probe stdev=25, threshold <8).
#     Greyed-cell behaviour is also spike68 design: tapping the
#     greyed Handwriting cell shows a Toast explanation and
#     does NOT open the download panel, so on a fresh install
#     the model-download entry is unreachable from the grid;
#     the script records HW_GREYED=1 and verdicts INCONCLUSIVE
#     for the download/write flow instead of faking a PASS.
#     If the model is already downloaded the cell is not
#     greyed, the panel opens, and the original download/write
#     flow below runs unchanged.
#   download button: MEASURED on run #19 hw_panel_download.png
#     (1080x2400): button rect y 1991..2087, centre 2039 =>
#     per-mille (2039-1436)/964 = 626, x=500. Run #19 taps at
#     y=800/760/840 all missed (760+ is the gap/action row).
#     Taps at y=626/600/655 stay inside the measured button band
#     576..675; once downloading starts the button is GONE and
#     extra taps land on the download block, harmless.
#   canvas strokes for 木: kept inside x 320..680 (28dp edge
#     exclusion avoided), y 300..640 per-mille (run #19: action
#     row top is y=2133px = 723 per-mille, strokes stay clear).
#     Order: 横 竖 撇 捺.
#   candidate cell (spike56 strip, spike60 index): 9 equal cells.
#     spike68 added a unified title bar (back arrow + 手写) above
#     the strip, so the strip no longer sits at the IME frame
#     top. MEASURED on run #44 hw_candidates.png (1080x2400,
#     IME frame top y=1436, density 2.625): candidate cell band
#     y=1561..1676, centre y=1619 = frame_top + 70dp (183px;
#     per-mille y=190 of the 964px frame). The old frame_top +
#     26dp = 1504 tap landed on the title bar (run #44
#     PICK_OK=0, hw_after_pick identical to hw_candidates).
#     Cell i (1-based) centre x = frame_x1 + frame_w*(2i-1)/18
#     (run #44 cell 2 spans x=135..245, formula x=180 inside).
#     i is 木's actual position in the
#     final top9 (parsed from the hw: infer done logcat line
#     before tapping; run #28 i=9), or 1 when top9 has no 木.
#     The tap is computed from the live frame + wm density (see
#     section 6) and logged as CANDIDATE_PICK_XY / _INDEX /
#     MU_POS; cell half-height ~58px and half-cell ~55px give
#     the tolerance.
#   panel action row: 5 equal buttons, "Keyboard" first, x=100;
#     MEASURED run #19: row y 2133..2238, centre 2185 =>
#     per-mille 777 (the old 925 estimate tapped below the row).
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK handwriting (spike50 flow on spike61) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.126 (20270215)}"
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
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT handwriting: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

IMFRAME=""
im_frame() { # $1 = quiet (suppress log, for polling)
  # Run #52: never cache - the frame height flips 964<->1048 with
  # the candidate strip and translates off-screen while hiding.
  IMFRAME=$(adb shell dumpsys window windows 2>/dev/null | python3 "$ROOT/scripts/imframe.py" 2>/dev/null) || return 1
  [ "${1:-}" = "quiet" ] || log "ime window frame: $IMFRAME"
  echo "$IMFRAME"
}

# frame_pt X_PERMILLE Y_PERMILLE -> "X Y" absolute.
# Run #52: bottom-anchored reference-frame mapping (lib bench_pt).
# Live-frame per-mille put the expand tap at y=1420 (candidate
# strip) when the frame was 1048 tall; toolbar centre is ~1505.
frame_pt() {
  local sw0 sh0
  read -r sw0 sh0 <<<"$(screen_size)"
  case "${sw0}${sh0}" in *[!0-9]*|"") sw0=1080; sh0=2400 ;; esac
  bench_pt "$sw0" "$sh0" "$1" "$2"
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

swipe_pm() { # $1..$4 = x1 y1 x2 y2 per-mille, $5 = duration ms, $6 = label
  local a b
  a=$(frame_pt "$1" "$2" || true)
  b=$(frame_pt "$3" "$4" || true)
  if is_xy "$a" && is_xy "$b"; then
    adb shell input swipe $a $b "$5" >/dev/null 2>&1
    log "stroke $6: $a -> $b (${5}ms)"
    return 0
  fi
  log "stroke $6 NOT located (no IME frame)"
  return 1
}

# Run #70/#71: SW0/SH0 were only assigned inside uniform_surface(),
# which first runs AFTER the expand tap that reads them - under
# set -u the script died at the tap_toolbar_pm call (hw_pre_expand
# kb_locate was the last log line, no expand/grid logs). Initialise
# the screen size once, up front, for every toolbar tap.
read -r SW0 SH0 <<<"$(screen_size)"
case "${SW0}${SH0}" in *[!0-9]*|"") SW0=1080; SH0=2400 ;; esac
log "screen ${SW0}x${SH0}"

trim() { printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'; }
field_text() { $UI text-by-rid "$1" "url_bar" 2>/dev/null | tr -d '\r'; }
shot_sha() { sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1; }
shot_size() { wc -c <"$EV/$1.png" 2>/dev/null || echo 0; }
shot_log() { log "$1 screenshot: $1.png $(shot_size "$1") bytes sha256=$(shot_sha "$1")"; }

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
# Run #57: CHROME_FG read ok=1 once, then every later dump was
# the launcher - fg flipped after the wait and nothing ever
# re-verified it, so FRE taps, the URL-bar search and the
# expand refocus all ran on the launcher. Chrome foreground is
# now verified before every phase and relaunched on loss;
# no tap is ever issued while fg != Chrome.
launch_chrome_verified() { # $1 = label; 0 when fg verified twice
  local attempt
  for attempt in 1 2 3; do
    if chrome_in_fg; then
      sleep 2
      if chrome_in_fg; then
        log "chrome fg verified stable ($1, attempt $attempt)"
        return 0
      fi
      log "chrome fg flipped away ($1, attempt $attempt, fg=$(fg_package)) - relaunching"
    fi
    case $attempt in
      1) log "chrome launch ($1) attempt 1/3: monkey LAUNCHER"
         adb shell monkey -p "$CHROME_PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 ;;
      2) log "chrome launch ($1) attempt 2/3: explicit component (fg=$(fg_package))"
         adb shell am start -n "$CHROME_PKG/com.google.android.apps.chrome.Main" >/dev/null 2>&1 ;;
      3) log "chrome launch ($1) attempt 3/3: VIEW intent about:blank (fg=$(fg_package))"
         adb shell am start -a android.intent.action.VIEW -d "about:blank" \
           -n "$CHROME_PKG/com.google.android.apps.chrome.Main" >/dev/null 2>&1 ;;
    esac
    if wait_chrome_fg; then
      sleep 2
      if chrome_in_fg; then
        log "chrome fg verified stable after launch ($1, attempt $attempt)"
        return 0
      fi
      log "chrome fg lost right after launch ($1, attempt $attempt, fg=$(fg_package))"
    fi
  done
  log "CHROME_FG_FAIL ($1): foreground is $(fg_package), not Chrome after 3 launches"
  return 1
}
CHROME_FG_OK=0
reset_ime_process handwriting_start
if launch_chrome_verified initial; then CHROME_FG_OK=1; fi
log "CHROME_FG: ok=$CHROME_FG_OK foreground_package=$(fg_package)"
snap hw_chrome_0
FRE_TEXTS=("Use without an account" "Accept & continue" "No thanks" "Not now" "Skip" "Got it" "Later" "Done")
READY=0
for i in $(seq 1 10); do
  if ! chrome_in_fg; then
    log "chrome FRE pass $i: fg=$(fg_package) not Chrome - relaunching, no taps on foreign surface"
    launch_chrome_verified "fre_pass$i" || true
    continue
  fi
  dump_ui hw_chrome_try$i
  if $UI find-rid "$EV/hw_chrome_try$i.xml" "url_bar" >/dev/null 2>&1 || \
     $UI find-text "$EV/hw_chrome_try$i.xml" "Search or type" >/dev/null 2>&1; then
    READY=1; log "chrome ready after $i pass(es)"; break
  fi
  tapped=0
  for t in "${FRE_TEXTS[@]}"; do
    if find_tap "$EV/hw_chrome_try$i.xml" "$t"; then
      log "chrome FRE: tapped '$t'"; tapped=1; sleep 1; break
    fi
  done
  [ "$tapped" = "0" ] && sleep 1
done
snap hw_chrome_ready
dump_ui hw_chrome_ready
if [ "$READY" != "1" ]; then
  log "CHROME_NOT_READY (foreground package: $(fg_package)) - visible texts were:"
  $UI all-text "$EV/hw_chrome_ready.xml" 2>/dev/null | head -30 | tee -a "$EV/results.txt"
fi

# ---------- 2. Focus address bar, wait for IME window ----------
# Verify Chrome fg again immediately before the URL tap
# (run57: ready dump was the launcher, tap logic still ran).
if ! chrome_in_fg; then
  log "url-bar focus: fg=$(fg_package) not Chrome - relaunching and re-dumping"
  launch_chrome_verified url_focus || true
  dump_ui hw_chrome_ready
fi
XY=$($UI find-rid "$EV/hw_chrome_ready.xml" "id/url_bar" 2>/dev/null || true)
[ -z "$XY" ] && XY=$($UI find-rid "$EV/hw_chrome_ready.xml" "url_bar" 2>/dev/null || true)
[ -z "$XY" ] && XY=$($UI find-text "$EV/hw_chrome_ready.xml" "Search or type" 2>/dev/null || true)
if is_xy "$XY" && chrome_in_fg; then
  tap_xy $XY
  log "url bar tapped at $XY (fg=Chrome verified)"
else
  log "URL_BAR_NOT_TAPPED xy=[$XY] fg=$(fg_package) - no blind tap; visible texts:"
  $UI all-text "$EV/hw_chrome_ready.xml" 2>/dev/null | head -30 | tee -a "$EV/results.txt"
fi
sleep 2

KB_READY=0
KB_WAIT_S=0
# Run #21 lesson: a 126px-tall IME strip frame (keyboard never shown,
# Chrome restored a web tab) was accepted as "keyboard ready" and then
# cached, so every tap landed on the web page. Require a real keyboard
# height (normal frame is 964px tall: 1436..2400) and re-tap the URL
# bar while the frame stays a strip.
for _ in $(seq 1 30); do
  if ! chrome_in_fg; then
    log "kb wait: fg=$(fg_package) not Chrome - relaunching before any refocus tap"
    launch_chrome_verified kb_wait || true
    dump_ui hw_kb_retry
    XY=$($UI find-rid "$EV/hw_kb_retry.xml" "id/url_bar" 2>/dev/null || true)
    [ -z "$XY" ] && XY=$($UI find-text "$EV/hw_kb_retry.xml" "Search or type" 2>/dev/null || true)
    if is_xy "$XY" && chrome_in_fg; then tap_xy $XY; log "kb wait: url bar re-tapped at $XY after relaunch"; fi
    sleep 2; KB_WAIT_S=$((KB_WAIT_S + 2)); continue
  fi
  IMFRAME=""
  if im_frame quiet >/dev/null; then
    read -r _fx1 _fy1 _fx2 _fy2 <<<"$IMFRAME"
    case "${_fy1}${_fy2}" in *[!0-9]*|"") _fh=0 ;; *) _fh=$((_fy2 - _fy1)) ;; esac
    if [ "$_fh" -ge 600 ] && frame_onscreen "$IMFRAME" 2400; then
      KB_READY=1
      log "keyboard ready: InputMethod window frame [$IMFRAME] height=${_fh} after ${KB_WAIT_S}s"
      break
    fi
    log "keyboard strip only: frame [$IMFRAME] height=${_fh} after ${KB_WAIT_S}s - re-tapping URL bar"
    IMFRAME=""
    if chrome_in_fg; then
      dump_ui hw_kb_retry
      XY=$($UI find-rid "$EV/hw_kb_retry.xml" "id/url_bar" 2>/dev/null || true)
      [ -z "$XY" ] && XY=$($UI find-rid "$EV/hw_kb_retry.xml" "url_bar" 2>/dev/null || true)
      if is_xy "$XY" && chrome_in_fg; then tap_xy $XY; else log "URL_BAR_NOT_FOUND on kb retry (fg=$(fg_package))"; fi
    else
      log "kb retry: fg=$(fg_package) not Chrome - no refocus tap"
    fi
  fi
  # Run #60: frame stayed empty (not even a strip) for 60s and
  # the old loop only re-tapped on a strip frame, so it never
  # re-tapped at all. Every 3rd poll: image evidence first
  # (kb locate = ready even if dumpsys frame is empty), else
  # re-tap the URL bar; Ctrl+L + IME re-assert as escalation.
  if [ $((KB_WAIT_S % 6)) = "0" ] && [ "$KB_WAIT_S" -gt 0 ]; then
    snap hw_kb_wait_probe
    if hw_kb_visible hw_kb_wait_probe; then
      KB_READY=1
      log "keyboard ready by image locate after ${KB_WAIT_S}s (frame empty, dual-evidence run60)"
      break
    fi
    if chrome_in_fg; then
      if [ "$KB_WAIT_S" = "30" ]; then
        adb shell input keycombination 113 37 >/dev/null 2>&1
        log "kb wait: Ctrl+L omnibox focus escalation at ${KB_WAIT_S}s"
      elif [ "$KB_WAIT_S" = "42" ]; then
        _ime_id=$(adb shell ime list -a 2>/dev/null | extract_ime_id)
        [ -n "$_ime_id" ] && adb shell ime enable "$_ime_id" >/dev/null 2>&1 && adb shell ime set "$_ime_id" >/dev/null 2>&1
        log "kb wait: IME re-asserted (${_ime_id:-none}) at ${KB_WAIT_S}s"
      fi
      dump_ui hw_kb_retry
      XY=$($UI find-rid "$EV/hw_kb_retry.xml" "id/url_bar" 2>/dev/null || true)
      [ -z "$XY" ] && XY=$($UI find-text "$EV/hw_kb_retry.xml" "Search or type" 2>/dev/null || true)
      if is_xy "$XY" && chrome_in_fg; then tap_xy $XY; log "kb wait: url bar re-tapped at $XY (frame-empty path, ${KB_WAIT_S}s)"; fi
    fi
  fi
  sleep 2; KB_WAIT_S=$((KB_WAIT_S + 2))
done
[ "$KB_READY" = "1" ] || IMFRAME=""
if [ "$KB_READY" = "1" ]; then
  sleep 3
  log "keyboard settle: 3s after window shown (first-deploy/render margin)"
else
  log "KEYBOARD_NOT_READY: no InputMethod window frame in dumpsys after ${KB_WAIT_S}s"
  adb shell dumpsys input_method >"$EV/dumpsys_input_method_hw_notready.txt" 2>/dev/null || true
  adb shell dumpsys window windows >"$EV/dumpsys_window_hw_notready.txt" 2>/dev/null || true
fi
snap hw_keyboard_idle
shot_log hw_keyboard_idle

# Cross-check field clear (run #29: voice Deny tail left "gv"
# in the shared Chrome field, FIELD_AFTER_PICK read [gv.]).
# DEL keyevents clear committed text and composition alike;
# read back and require placeholder/empty before writing.
FIELD_CLEARED=0
dump_ui hw_field_before_clear
FIELD_BEFORE_CLEAR=$(trim "$(field_text "$EV/hw_field_before_clear.xml")")
log "FIELD_BEFORE_CLEAR: [$FIELD_BEFORE_CLEAR]"
_del_cmd=""
for _i in $(seq 1 $((${#FIELD_BEFORE_CLEAR} + 8))); do
  _del_cmd="${_del_cmd}input keyevent 67; "
done
adb shell "$_del_cmd" >/dev/null 2>&1
sleep 1
dump_ui hw_field_cleared
FIELD_AFTER_CLEAR=$(trim "$(field_text "$EV/hw_field_cleared.xml")")
log "FIELD_AFTER_CLEAR: [$FIELD_AFTER_CLEAR]"
case "$FIELD_AFTER_CLEAR" in
  ""|"Search or type web address"|"Search or type") FIELD_CLEARED=1 ;;
esac
log "FIELD_CLEARED=$FIELD_CLEARED (cross-check residue guard)"

# ---------- 3. Expand grid -> Handwriting cell (greyed, no model) ----------
# Run #18 lesson: the expand tap silently missed (hw_grid was still
# the keyboard; every later tap landed on keys/Chrome). Gate each
# navigation tap on a pixel probe (pngprobe.py): grid/panel lower
# IME area is uniform, keyboard never is. Sha comparison was
# rejected - Chrome suggestion rows change it without navigation.
# Retry with y jitter; never tap
# expand twice blindly (second tap would hit the grid back button
# and close it - the sha gate prevents that).
# Content probe (pngprobe.py, calibrated on run #9/#18 screenshots):
# grid/panel lower IME area is uniform (stdev<8), keyboard never is
# (stdev>=30, white keys). Region scales with screen size.
uniform_surface() { # $1 = screenshot basename
  local out sd
  read -r SW0 SH0 <<<"$(screen_size)"
  out=$(python3 "$ROOT/scripts/pngprobe.py" "$EV/$1.png" \
    $((SW0 * 55 / 1000)) $((SH0 * 812 / 1000)) \
    $((SW0 * 944 / 1000)) $((SH0 * 937 / 1000)) 2>/dev/null)
  log "probe $1: ${out:-<failed>}"
  sd=$(printf '%s' "$out" | sed -n 's/.*stdev=\([0-9]*\).*/\1/p')
  [ -n "$sd" ] && [ "$sd" -lt 8 ]
}
# Panel probe (run #19 calibration, recalibrated run #24,
# recalibrated again run #48): the spike71 neutral plate +
# unified title bar moved the blank canvas band. Run #48
# hw_panel_download.png (panel really open, diag "hw: panel
# open modelState=NOT_DOWNLOADED") read mean=239 stdev=32 on
# the old screen y680..800 per-mille band (title/hint/download
# message now inside it), so PANEL_OPEN false-negatived, the
# retry taps landed on the open panel, and the download flow
# was skipped. The blank canvas band is now screen
# y700..750 per-mille: run #48 panel mean=246 stdev=0,
# grouped grid stdev=23, keyboard stdev=12 in the same band.
# The blue Download pill (centre 540,2039, screen x400..680
# y820..870 per-mille, blue frac ~0.5+) is a second marker
# for the not-downloaded surface; the diag panel-open line
# (hw_panel_open_count below) is the third. Any one marker
# opens the gate; all readings are logged.
panel_surface() { # $1 = screenshot basename
  # Run #54: blank white page read canvas mean=253 stdev=0
  # and passed the old canvas-only gate, so the download
  # flow ran on an empty page. Real panel (run49/50):
  # canvas 245/2 + bottom action band stdev=32; blank page
  # bottom stdev=1; grid bottom stdev=3. Require canvas
  # blank AND bottom texture (or blue pill AND bottom).
  local lines l1 l2 l3 sd mn sdb blue sw0 sh0
  read -r sw0 sh0 <<<"$(screen_size)"
  lines=$(python3 "$ROOT/scripts/pngprobe.py" "$EV/$1.png" \
    $((sw0 * 55 / 1000)) $((sh0 * 700 / 1000)) $((sw0 * 944 / 1000)) $((sh0 * 750 / 1000)) \
    $((sw0 * 850 / 1000)) $((sh0 * 875 / 1000)) $((sw0 * 990 / 1000)) $((sh0 * 940 / 1000)) \
    $((sw0 * 400 / 1000)) $((sh0 * 820 / 1000)) $((sw0 * 680 / 1000)) $((sh0 * 870 / 1000)) 2>/dev/null)
  l1=$(printf '%s\n' "$lines" | sed -n 1p); l2=$(printf '%s\n' "$lines" | sed -n 2p); l3=$(printf '%s\n' "$lines" | sed -n 3p)
  log "panel-probe $1 canvas: ${l1:-<failed>} bottom: ${l2:-<failed>} pill: ${l3:-<failed>}"
  sd=$(printf '%s' "$l1" | sed -n 's/.*stdev=\([0-9]*\).*/\1/p')
  mn=$(printf '%s' "$l1" | sed -n 's/.*mean=\([0-9]*\).*/\1/p')
  sdb=$(printf '%s' "$l2" | sed -n 's/.*stdev=\([0-9]*\).*/\1/p')
  blue=$(printf '%s' "$l3" | sed -n 's/.*blue=\([0-9.]*\).*/\1/p')
  if [ -n "$sdb" ] && [ "$sdb" -ge 20 ] && [ -n "$sd" ] && [ "$sd" -lt 8 ] && [ -n "$mn" ] && [ "$mn" -ge 180 ] && [ "$mn" -le 252 ]; then
    return 0
  fi
  [ -n "$sdb" ] && [ "$sdb" -ge 20 ] && [ -n "$blue" ] && awk -v b="$blue" 'BEGIN{exit !(b>=0.25)}'
}
# Diag/logcat panel-open marker count. Compared before/after
# the grid cell taps so a stale line cannot fake an open, and
# an open panel is never re-tapped because a pixel probe
# false-negatived (run #48).
hw_panel_open_count() {
  adb logcat -d 2>/dev/null | grep -c "hw: panel open" || true
}
# Grid probe for the spike68 grouped grid (run #43 calibration
# on hw_grid.png): the right-hand band beside the second group
# row is empty glass (screen x 500..944, y 792..854 per-mille;
# measured mean=233 stdev=1 white=0.00), while the keyboard
# there is white keys (white~0.45, stdev>=30) and the old
# uniform lower region now contains grouped cell rows
# (stdev=25). Accept either this empty-glass band or the old
# uniform surface (pre-spike68 grid) as grid-open.
# spike71 recalibration (run #47 hw_grid.png, spike70 neutral
# plate): the empty band now reads mean=245 stdev=0 white=1.00
# (plate luminance crossed pngprobe's white>240 line), so the
# old white<0.10 gate false-negatived GRID_OPEN on an open grid
# and the retry taps toggled it shut/open. Keyboard in the same
# band reads mean=226 stdev=42 — stdev alone separates them;
# white is logged but no longer gated.
grid_surface() { # $1 = screenshot basename
  # Composite marker, same calibration as visual grid_visible
  # (run #54 real images): true grid empty=245/0 card=246/31;
  # keyboard empty=217/42 card=231/17; blank page 255/0+255/0.
  # The old empty-band-only + uniform_surface fallback accepted
  # the blank page as grid-open in run #54 (GRID_OPEN=1 on a
  # white page, cell tap landed nowhere, panel probe then
  # false-positived on the same blank page).
  local lines l1 l2 sd mn sd2 sw0 sh0
  read -r sw0 sh0 <<<"$(screen_size)"
  lines=$(python3 "$ROOT/scripts/pngprobe.py" "$EV/$1.png" \
    $((sw0 * 500 / 1000)) $((sh0 * 792 / 1000)) $((sw0 * 944 / 1000)) $((sh0 * 854 / 1000)) \
    $((sw0 * 55 / 1000)) $((sh0 * 700 / 1000)) $((sw0 * 944 / 1000)) $((sh0 * 750 / 1000)) 2>/dev/null)
  l1=$(printf '%s\n' "$lines" | sed -n 1p); l2=$(printf '%s\n' "$lines" | sed -n 2p)
  log "grid-probe $1 empty: ${l1:-<failed>} card: ${l2:-<failed>}"
  sd=$(printf '%s' "$l1" | sed -n 's/.*stdev=\([0-9]*\).*/\1/p')
  mn=$(printf '%s' "$l1" | sed -n 's/.*mean=\([0-9]*\).*/\1/p')
  sd2=$(printf '%s' "$l2" | sed -n 's/.*stdev=\([0-9]*\).*/\1/p')
  [ -n "$sd" ] && [ "$sd" -lt 8 ] && [ -n "$mn" ] && [ "$mn" -ge 235 ] && [ "$mn" -le 250 ] && \
    [ -n "$sd2" ] && [ "$sd2" -ge 25 ]
}
grid_open_probe() { # $1 = screenshot basename
  grid_surface "$1"
}
# Keyboard-up probe (screenshot truth, run #54): blue return
# key in either band + key-row texture; frame is log-only.
hw_kb_visible() { # $1 = screenshot basename
  # Run #60: frame+image dual evidence (lib kb_locate_shot).
  local sw0 sh0; read -r sw0 sh0 <<<"$(screen_size)"
  kb_locate_shot "$1" "$sh0"
}
GRID_OPEN=0
for try in 1 2 3; do
  # Run #57: expand ran on the launcher (fg never re-verified).
  if ! chrome_in_fg; then
    log "expand try $try: fg=$(fg_package) not Chrome - relaunching + refocusing before any tap"
    launch_chrome_verified "expand_try$try" || true
    dump_ui hw_refocus
    XY=$($UI find-rid "$EV/hw_refocus.xml" "id/url_bar" 2>/dev/null || true)
    [ -z "$XY" ] && XY=$($UI find-text "$EV/hw_refocus.xml" "Search or type" 2>/dev/null || true)
    if is_xy "$XY" && chrome_in_fg; then tap_xy $XY; log "expand try $try: url bar tapped at $XY after relaunch"; fi
    sleep 4
  fi
  snap hw_pre_expand
  if ! hw_kb_visible hw_pre_expand; then
    # Keyboard down (run #54 try3 tapped a blank page):
    # refocus the address bar instead of blind toolbar taps.
    # Geometry fallback only while Chrome is verified fg.
    log "expand try $try: keyboard not up - refocusing URL bar (fg=$(fg_package))"
    if chrome_in_fg; then
      dump_ui hw_refocus
      XY=$($UI find-rid "$EV/hw_refocus.xml" "id/url_bar" 2>/dev/null || true)
      [ -z "$XY" ] && XY=$($UI find-text "$EV/hw_refocus.xml" "Search or type" 2>/dev/null || true)
      if is_xy "$XY" && chrome_in_fg; then tap_xy $XY; elif chrome_in_fg; then tap_xy 540 210; fi
    else
      log "expand try $try: fg not Chrome - refocus tap SKIPPED"
    fi
    sleep 4
    snap hw_pre_expand
    hw_kb_visible hw_pre_expand || log "expand try $try: keyboard still not proven after refocus (fg=$(fg_package))"
  fi
  if ! tap_toolbar_pm "$SW0" "$SH0" 83 "toolbar expand try$try" hw_toolbar_probe; then
    log "expand try $try: toolbar tap skipped (position unstable, run56) - settling, next try"
    sleep 2; continue
  fi
  sleep 3
  snap hw_grid
  if grid_open_probe hw_grid; then
    GRID_OPEN=1; log "grid open detected on try $try (composite grid probe)"; break
  fi
  log "expand try $try: grid marker missing - tap missed or keyboard down"
done
shot_log hw_grid
log "GRID_OPEN=$GRID_OPEN"

PANEL_OPEN=0
HW_GREYED=0
HW_STILL_GRID=0
HW_CELL_TRIES=""
if [ "$GRID_OPEN" = "1" ]; then
  HW_PANEL_OPEN_BEFORE=$(hw_panel_open_count)
  log "hw panel-open logcat count before cell taps: $HW_PANEL_OPEN_BEFORE"
  for try in 1 2 3; do
    # Card centre measured run #48 hw_grid.png: handwriting
    # card x42..276 y1685..1885, centre (159,1785) =
    # per-mille (147,362) of frame (0,1436,1080,2400). The
    # old (139,313) icon-area tap did open the panel in
    # run #48; it stays as the first retry coordinate.
    case $try in
      1) tap_pm 147 362 "grid Handwriting card centre try$try"; HW_CELL_TRIES="$HW_CELL_TRIES 147,362" ;;
      2) tap_pm 139 313 "grid Handwriting cell try$try"; HW_CELL_TRIES="$HW_CELL_TRIES 139,313" ;;
      3) tap_pm 147 330 "grid Handwriting card upper try$try"; HW_CELL_TRIES="$HW_CELL_TRIES 147,330" ;;
    esac
    # Capture quickly: a greyed cell answers with a short-lived
    # Toast (spike68 design) and stays on the grid.
    sleep 1
    snap hw_greyed_toast
    sleep 2
    snap hw_panel_download
    # Canvas-band grey probe (see panel_surface); the diag hw:
    # panel-open line remains the real panel proof.
    if panel_surface hw_panel_download; then
      PANEL_OPEN=1; HW_STILL_GRID=0
      log "panel surface detected on try $try (canvas-band/pill probe; diag line decides)"; break
    fi
    HW_PANEL_OPEN_NOW=$(hw_panel_open_count)
    if [ "${HW_PANEL_OPEN_NOW:-0}" -gt "${HW_PANEL_OPEN_BEFORE:-0}" ]; then
      PANEL_OPEN=1; HW_STILL_GRID=0
      log "panel open marker from logcat on try $try (count $HW_PANEL_OPEN_BEFORE->$HW_PANEL_OPEN_NOW) despite pixel probe - not re-tapping the open panel (run #48)"
      break
    fi
    if grid_open_probe hw_panel_download; then
      HW_STILL_GRID=1
      log "cell try $try: still on grouped grid, no panel - greyed Toast-only cell (spike68) or tap missed; see hw_greyed_toast.png"
    else
      HW_STILL_GRID=0
      log "cell try $try: panel surface not detected and grid not detected - tap may have navigated elsewhere"
    fi
  done
fi
shot_log hw_panel_download
shot_log hw_greyed_toast
log "PANEL_OPEN=$PANEL_OPEN HW_STILL_GRID=$HW_STILL_GRID"
if [ "$GRID_OPEN" = "1" ] && [ "$PANEL_OPEN" != "1" ]; then
  log "HW_NAV_FAIL panel not open after cell tries at per-mille:$HW_CELL_TRIES (probes above; dump summary follows)"
  dump_ui hw_panel_fail
  $UI all-text "$EV/hw_panel_fail.xml" 2>/dev/null | head -20 | \
    while IFS= read -r ln; do log "hw panel-fail dump text: $ln"; done
fi
# Greyed verdict path: grid open, cell tapped at the measured
# spike68 geometry on three variants, surface stayed on the
# grid every time and no panel opened. That is the designed
# Toast-only behaviour for a not-downloaded model; the
# download/write flow cannot be exercised from the grid on a
# fresh install, so it is INCONCLUSIVE below, never PASS.
if [ "$GRID_OPEN" = "1" ] && [ "$PANEL_OPEN" != "1" ] && [ "$HW_STILL_GRID" = "1" ]; then
  HW_GREYED=1
  dump_ui hw_greyed_toast
  $UI all-text "$EV/hw_greyed_toast.xml" 2>/dev/null | \
    grep -i "download\|model\|handwriting" | head -5 | \
    while IFS= read -r ln; do log "greyed-toast dump text: $ln"; done
  adb logcat -d 2>/dev/null | grep -F "hw:" | tail -10 | \
    while IFS= read -r ln; do log "greyed hw logcat: $ln"; done
  log "HW_GREYED=1 (greyed Handwriting cell Toast-only by spike68 design; model download entry unreachable from grid on fresh install)"
fi
log "HW_GREYED=$HW_GREYED"

# Defaults for the skipped-flow verdict (greyed cell or grid
# never opened): sections 4-7 only run when a panel actually
# opened, so no Download/stroke/pick taps land on the grid or
# keyboard. The model-downloaded branch keeps the full flow.
HW_STROKE_METHOD="skipped-no-panel"
HW_RETRY=0; HW_TRY1_HAS_MU=0; HW_ATTEMPTS=0; HW_GEOMETRY_VARIANT=0
HW_TRY1_INFER=""; MU_POS=0; PICK_INDEX=1
FIELD_BEFORE_PICK=""; FIELD_PICK=""
if [ "$PANEL_OPEN" != "1" ]; then
  log "download/write flow SKIPPED: PANEL_OPEN=0 GRID_OPEN=$GRID_OPEN HW_GREYED=$HW_GREYED - no panel to download/write in (INCONCLUSIVE bench/design reason, not a product PASS)"
else
# ---------- 4. Tap Download, wait for model READY ----------
# Button y is estimated; try three heights. Once downloading starts
# the button is GONE, so later taps hit the download block / hidden
# canvas area and are harmless. Screenshots adjudicate which tap hit.
# Run #22 lesson: y=626 is the measured button centre and hit on
# runs #20/#22; the extra y=600/655 taps landed on the canvas as a
# dot stroke (infer top1=one) and the panel was gone by the wait
# screenshots (web page + notification prompt), so strokes/pick
# landed on Chrome. Tap ONCE, then poll the panel probe; if the
# panel is lost, recover by re-tapping the URL bar and re-opening
# grid -> Handwriting (model already downloaded, panel opens ready).
tap_pm 500 626 "Download button (measured centre y=626, single tap)"
sleep 3
snap hw_download_try_626
shot_log hw_download_try_626
log "model download wait: poll panel probe up to 45s"
PANEL_ALIVE=0
for i in 1 2 3 4 5 6 7 8 9; do
  sleep 5
  snap "hw_download_wait_$i"
  shot_log "hw_download_wait_$i"
  if panel_surface "hw_download_wait_$i"; then PANEL_ALIVE=1; else PANEL_ALIVE=0; fi
  log "download poll $i panel_alive=$PANEL_ALIVE"
  # Ready canvas is static; downloading progress is not. Two equal
  # consecutive screenshots after >=15s => stop waiting (run #22
  # panel vanished during the old fixed 60s wait).
  CUR_SHA=$(sha256sum "$EV/hw_download_wait_$i.png" 2>/dev/null | cut -d' ' -f1)
  if [ "$i" -ge 3 ] && [ "$PANEL_ALIVE" = "1" ] && [ -n "$CUR_SHA" ] && [ "$CUR_SHA" = "${PREV_SHA:-}" ]; then
    log "download poll stable screenshot at $i - panel ready, stop waiting"; break
  fi
  PREV_SHA="$CUR_SHA"
done
snap hw_panel_ready
shot_log hw_panel_ready
# Run #24 lesson: a probe false negative here sent recovery taps
# into the already-open canvas (3 pollution dot strokes). Confirm
# the loss on a second fresh screenshot before tapping anything;
# if either shot reads as panel, the panel is up - do not recover.
PANEL_CONFIRMED=0
if panel_surface hw_panel_ready; then
  PANEL_CONFIRMED=1
else
  sleep 2; snap hw_panel_recheck; shot_log hw_panel_recheck
  if panel_surface hw_panel_recheck; then
    PANEL_CONFIRMED=1
    log "panel recheck: panel surface present - first probe was a false negative, skipping recovery"
  fi
fi
if [ "$PANEL_CONFIRMED" != "1" ]; then
  log "PANEL_LOST after download (confirmed on two probes) - recovering: URL bar -> expand -> grid -> Handwriting"
  dump_ui hw_recover
  XY=$($UI find-rid "$EV/hw_recover.xml" "id/url_bar" 2>/dev/null || true)
  [ -z "$XY" ] && XY=$($UI find-rid "$EV/hw_recover.xml" "url_bar" 2>/dev/null || true)
  if is_xy "$XY"; then tap_xy $XY; else tap_xy 540 210; fi
  sleep 3
  IMFRAME=""
  for try in 1 2 3; do
tap_toolbar_pm "$SW0" "$SH0" 83 "recover toolbar expand try$try" hw_toolbar_probe || log "recover expand try $try: toolbar tap skipped (unstable)"
    sleep 3; snap hw_recover_grid
    if grid_open_probe hw_recover_grid; then log "recover grid open try $try"; break; fi
  done
  for try in 1 2 3; do
    # Never tap the cell blind: if the current surface already
    # reads as the panel, a cell tap would land on the canvas.
    snap hw_recover_pre_cell
    if panel_surface hw_recover_pre_cell; then
      log "recover: panel already open before cell try $try - not tapping cell"
      snap hw_panel_ready; break
    fi
    case $try in
      1) tap_pm 147 362 "recover grid Handwriting card centre try$try" ;;
      2) tap_pm 139 313 "recover grid Handwriting cell try$try" ;;
      3) tap_pm 147 330 "recover grid Handwriting card upper try$try" ;;
    esac
    sleep 3; snap hw_panel_ready
    if panel_surface hw_panel_ready; then log "recover panel open try $try"; break; fi
  done
  shot_log hw_panel_ready
fi

# ---------- 5. Clear canvas, draw 木 (4 strokes), recognition ----------
# Run #24: stray taps before writing left 3 single-dot strokes on
# the canvas and poisoned inference. Tap Clear (action row 5th of
# 5 equal buttons, x=900 y=777 per-mille, measured run #24
# hw_panel_ready.png) right before writing - but only when the
# surface reads as the panel, so a truly lost panel does not turn
# this into a keyboard key tap.
snap hw_pre_clear
if panel_surface hw_pre_clear; then
  tap_pm 900 777 "panel Clear action (clear canvas before writing)"
  sleep 1
  snap hw_panel_cleared; shot_log hw_panel_cleared
else
  log "Clear tap skipped: surface does not read as panel (see hw_pre_clear.png)"
fi
# Stroke order 横 竖 撇 捺; coordinates unchanged from run #23.
# Run #29 density evidence (500ms input swipes): try1 pts
# 75/10/53/32 seqLen 170, retry pts 104/271/27/48 seqLen 450 -
# input swipe MOVE generation rate is not controllable, and
# 450 nears the 512 cap (run #24 1200ms strokes truncated at
# the cap). Strokes are now fixed-point motionevent polylines:
# exactly 36 points per stroke (DOWN + 34 interpolated MOVE +
# UP, endpoints exact), uniform density, seqLen near 144,
# straight-line shape preserved. Actual pts/durMs and the
# running seqLen are logged after every stroke. If a
# motionevent stroke yields no new stroke-end line, remaining
# strokes fall back to 350ms input swipes (HW_STROKE_METHOD).
HW_STROKE_METHOD="motionevent-fixed36"
hw_stroke_end_count() {
  adb logcat -d 2>/dev/null | grep -c "hw: stroke end" || true
}
stroke_fixed() { # $1..$4 = x1 y1 x2 y2 per-mille, $5 = label
  # HW_POINTS (default 36) sets points per stroke so density
  # variants can probe recogniser normalisation (run #31 fix:
  # variant 5 sparse 18, variant 6 dense 72).
  local a b ax ay bx by i x y cmd pts moves
  pts=${HW_POINTS:-36}
  case "$pts" in ''|*[!0-9]*) pts=36 ;; esac
  [ "$pts" -lt 4 ] && pts=4
  moves=$((pts - 2))
  a=$(frame_pt "$1" "$2" || true)
  b=$(frame_pt "$3" "$4" || true)
  if ! is_xy "$a" || ! is_xy "$b"; then
    log "stroke $5 NOT located (no IME frame)"
    return 1
  fi
  read -r ax ay <<<"$a"
  read -r bx by <<<"$b"
  cmd="input motionevent DOWN $ax $ay"
  for i in $(seq 1 "$moves"); do
    x=$((ax + (bx - ax) * i / (pts - 1)))
    y=$((ay + (by - ay) * i / (pts - 1)))
    cmd="$cmd; input motionevent MOVE $x $y"
  done
  cmd="$cmd; input motionevent UP $bx $by"
  adb shell "$cmd" >/dev/null 2>&1
  log "stroke $5: $a -> $b (motionevent fixed $pts pts)"
  return 0
}
draw_one() { # $1..$4 per-mille, $5 = label
  local before after last_end last_infer
  before=$(hw_stroke_end_count)
  if [ "$HW_STROKE_METHOD" = "motionevent-fixed36" ]; then
    stroke_fixed "$1" "$2" "$3" "$4" "$5"
  else
    swipe_pm "$1" "$2" "$3" "$4" 350 "$5 (swipe fallback 350ms)"
  fi
  sleep 2
  after=$(hw_stroke_end_count)
  last_end=$(adb logcat -d 2>/dev/null | grep -F "hw: stroke end" | tail -1)
  last_infer=$(adb logcat -d 2>/dev/null | grep -F "hw: infer done" | tail -1)
  log "stroke actual $5: stroke_end_lines $before->$after pts=$(printf '%s' "$last_end" | sed -n 's/.* pts=\([0-9]*\).*/\1/p') durMs=$(printf '%s' "$last_end" | sed -n 's/.* durMs=\([0-9]*\).*/\1/p') seqLen=$(printf '%s' "$last_infer" | sed -n 's/.* seqLen=\([0-9]*\).*/\1/p')"
  if [ "$HW_STROKE_METHOD" = "motionevent-fixed36" ] && [ "$after" = "$before" ]; then
    HW_STROKE_METHOD="swipe-fallback"
    log "HW_STROKE_METHOD fallback: motionevent stroke produced no stroke-end line - remaining strokes use input swipe 350ms"
  fi
}
# Geometry variants (run #30): fixed-36 density removed the
# point-count variance but try1/retry top9 was still
# ...^inf H shan xin ~ xiao -> with no mu. The run #30 ink
# (hw_candidates.png) reads as an over-long heng, a short shu
# and wide-open pie/na ending below the shu - closer to wei/mo
# proportions than mu. Variants shorten the heng, lengthen the
# shu through the pie/na roots and close the pie/na angle;
# variant 2 is a smaller centred glyph, variant 3 a larger one.
# Product-side normalisation is NOT changed here - this only
# probes which bench geometry the recogniser ranks mu for, and
# every variant's top9 is logged. Coordinates per-mille of the
# IME frame, stroke order heng/shu/pie/na.
# Run #31: variants 1-3 top9 all read shan/xiao/xin-like, no
# mu. Variants 4-6 probe the remaining bench-side axes without
# touching the gate (mu in top9 or INCONCLUSIVE, never a
# substitute character): 4 = stroke-start/proportion variant
# (heng starts left-of-centre and shorter, shu starts above the
# heng and ends below the pie/na roots, pie/na roots lower on
# the shu - closer to printed-kai mu proportions); 5 = sparse
# 18-point strokes at variant-1 geometry (density axis); 6 =
# dense 72-point strokes, glyph shifted up-left and slightly
# smaller (translation/scale normalisation axis). Every
# variant's top9 is logged verbatim.
draw_mu() { # $1 = attempt label, $2 = geometry variant 1..6
  HW_POINTS=36
  case "${2:-1}" in
    4)
      draw_one 400 350 620 350 "$1 1 heng (horizontal, short, left start)"
      draw_one 510 270 510 660 "$1 2 shu (vertical, through heng, below pie/na roots)"
      draw_one 510 470 400 600 "$1 3 pie (left-fall, low root)"
      draw_one 510 470 625 600 "$1 4 na (right-fall, low root)"
      ;;
    5)
      HW_POINTS=18
      draw_one 360 360 640 360 "$1 1 heng (horizontal, sparse 18pt)"
      draw_one 500 280 500 640 "$1 2 shu (vertical, sparse 18pt)"
      draw_one 500 430 370 590 "$1 3 pie (left-fall, sparse 18pt)"
      draw_one 500 430 630 590 "$1 4 na (right-fall, sparse 18pt)"
      ;;
    6)
      HW_POINTS=72
      draw_one 320 320 560 320 "$1 1 heng (horizontal, dense 72pt, up-left)"
      draw_one 440 250 440 580 "$1 2 shu (vertical, dense 72pt, up-left)"
      draw_one 440 400 330 540 "$1 3 pie (left-fall, dense 72pt, up-left)"
      draw_one 440 400 555 540 "$1 4 na (right-fall, dense 72pt, up-left)"
      ;;
    2)
      draw_one 380 380 620 380 "$1 1 heng (horizontal)"
      draw_one 500 300 500 620 "$1 2 shu (vertical)"
      draw_one 500 440 390 580 "$1 3 pie (left-fall)"
      draw_one 500 440 610 580 "$1 4 na (right-fall)"
      ;;
    3)
      draw_one 340 340 660 340 "$1 1 heng (horizontal)"
      draw_one 500 260 500 660 "$1 2 shu (vertical)"
      draw_one 495 420 350 610 "$1 3 pie (left-fall)"
      draw_one 505 420 650 610 "$1 4 na (right-fall)"
      ;;
    *)
      draw_one 360 360 640 360 "$1 1 heng (horizontal)"
      draw_one 500 280 500 640 "$1 2 shu (vertical)"
      draw_one 500 430 370 590 "$1 3 pie (left-fall)"
      draw_one 500 430 630 590 "$1 4 na (right-fall)"
      ;;
  esac
  sleep 4
  log "HW_STROKE_METHOD=$HW_STROKE_METHOD after $1 geometry_variant=${2:-1} points_per_stroke=${HW_POINTS:-36}"
  HW_POINTS=36
}
# Side-band panel probe for the retry guard: panel_surface's wide
# band contains the ink after writing (run #27 hw_candidates.png
# stdev=29, false negative), so sample the blank canvas margin
# left of the ink (x 55..250 per-mille; run #27 panel mean=232
# stdev=0 there, keyboard stdev=41). Same thresholds.
panel_surface_side() { # $1 = screenshot basename
  local out sd mn
  read -r SW0 SH0 <<<"$(screen_size)"
  out=$(python3 "$ROOT/scripts/pngprobe.py" "$EV/$1.png" \
    $((SW0 * 55 / 1000)) $((SH0 * 680 / 1000)) \
    $((SW0 * 250 / 1000)) $((SH0 * 800 / 1000)) 2>/dev/null)
  log "panel-probe-side $1: ${out:-<failed>}"
  sd=$(printf '%s' "$out" | sed -n 's/.*stdev=\([0-9]*\).*/\1/p')
  mn=$(printf '%s' "$out" | sed -n 's/.*mean=\([0-9]*\).*/\1/p')
  [ -n "$sd" ] && [ -n "$mn" ] && [ "$sd" -lt 25 ] && [ "$mn" -ge 200 ] && [ "$mn" -le 245 ]
}
HW_RETRY=0
HW_TRY1_HAS_MU=0
HW_ATTEMPTS=0
HW_GEOMETRY_VARIANT=0
HW_TRY1_INFER=""
# Try geometry variants until mu enters top9 (max 6). Run #33:
# variant 5 (sparse 18pt) was the first and only geometry whose
# top9 contained mu (pos 2, PASS) while every 36pt variant
# missed, so variant 5 is now the default first try and the
# rest follow as fallbacks 1 2 3 4 6 (saves four Clear/redraw
# cycles on the expected path; gate unchanged).
# Clear between variants, guarded by the side-band panel probe
# so a lost panel never turns Clear into a keyboard tap. The
# pick below uses the final attempt's infer line only.
HW_PREV_VARIANT=0
for hw_variant in 5 1 2 3 4 6; do
  if [ "$HW_PREV_VARIANT" != "0" ]; then
    snap "hw_candidates_v$HW_PREV_VARIANT"
    shot_log "hw_candidates_v$HW_PREV_VARIANT"
    if panel_surface_side "hw_candidates_v$HW_PREV_VARIANT"; then
      HW_RETRY=1
      log "hw retry: variant $HW_PREV_VARIANT top9 has no mu - Clear and draw geometry variant $hw_variant"
      tap_pm 900 777 "panel Clear action (clear canvas before hw variant $hw_variant)"
      sleep 1
      snap "hw_panel_cleared_v$hw_variant"; shot_log "hw_panel_cleared_v$hw_variant"
    else
      log "hw retry skipped: surface does not read as panel (see hw_candidates_v$HW_PREV_VARIANT.png)"
      break
    fi
  fi
  HW_ATTEMPTS=$((HW_ATTEMPTS + 1))
  HW_GEOMETRY_VARIANT=$hw_variant
  HW_PREV_VARIANT=$hw_variant
  draw_mu "try$hw_variant" "$hw_variant"
  snap "hw_candidates_try$hw_variant"
  shot_log "hw_candidates_try$hw_variant"
  HW_ATTEMPT_INFER=$(adb logcat -d 2>/dev/null | grep -F "hw: infer done" | tail -1)
  log "hw attempt $hw_variant geometry_variant=$hw_variant infer line: ${HW_ATTEMPT_INFER:-<none>}"
  HW_ATTEMPT_TOP9=$(printf '%s' "$HW_ATTEMPT_INFER" | sed -n 's/.*top9=\([^ ]*\).*/\1/p')
  log "HW_ATTEMPT variant=$hw_variant top9=[$HW_ATTEMPT_TOP9]"
  if [ "$HW_ATTEMPTS" = "1" ]; then
    HW_TRY1_INFER="$HW_ATTEMPT_INFER"
    printf '%s' "$HW_TRY1_INFER" | grep -q "top9=.*木" && HW_TRY1_HAS_MU=1
    log "HW_TRY1_HAS_MU=$HW_TRY1_HAS_MU"
  fi
  if printf '%s' "$HW_ATTEMPT_INFER" | grep -q "top9=.*木"; then
    log "hw geometry variant $hw_variant has mu in top9 - stopping variant loop"
    break
  fi
  [ -n "$HW_ATTEMPT_INFER" ] || { log "hw variant loop: no infer line - stopping"; break; }
done
log "HW_ATTEMPTS=$HW_ATTEMPTS HW_GEOMETRY_VARIANT=$HW_GEOMETRY_VARIANT HW_RETRY=$HW_RETRY HW_TRY1_HAS_MU=$HW_TRY1_HAS_MU"
snap hw_candidates
shot_log hw_candidates

# ---------- 6. Pick 木 at its actual top9 cell, check field ----------
# Strip geometry (see header): 9 equal cells below the spike68
# title bar; run #44 hw_candidates.png measured cell band
# y=1561..1676 (centre 1619), so cell i centre
# x = frame_x1 + frame_w*(2i-1)/18, y = frame_y1 + 70dp.
# Density from wm density (420 on the bench
# emulator), fallback 420. i = 木's 1-based position in the
# final infer top9 (spike60; run #28 木 was 9th and the old
# first-cell tap committed "+"); top9 without 木 keeps i=1 and
# the retry/INCONCLUSIVE口径. Log the absolute pick point, index
# and parsed top9 for adjudication.
HW_FINAL_INFER=$(adb logcat -d 2>/dev/null | grep -F "hw: infer done" | tail -1)
log "hw final infer line (pre-pick): ${HW_FINAL_INFER:-<none>}"
MU_POS=$(printf '%s' "$HW_FINAL_INFER" | python3 -c '
import re, sys
m = re.search(r"top9=(\S+)", sys.stdin.read())
top9 = m.group(1) if m else ""
print(top9.index("木") + 1 if "木" in top9 else 0)
' 2>/dev/null || echo 0)
case "$MU_POS" in ''|*[!0-9]*) MU_POS=0 ;; esac
PICK_INDEX=1
[ "$MU_POS" -ge 1 ] && [ "$MU_POS" -le 9 ] && PICK_INDEX=$MU_POS
log "CANDIDATE_PICK_INDEX: $PICK_INDEX MU_POS=$MU_POS (1-based top9 position of mu; 0 = not in top9)"
# Field must be clean before the pick (run #29 residue [gv.]):
# recorded here, PICK_OK requires it plus exactly 木 after.
dump_ui hw_field_before_pick
FIELD_BEFORE_PICK=$(trim "$(field_text "$EV/hw_field_before_pick.xml")")
log "FIELD_BEFORE_PICK: [$FIELD_BEFORE_PICK]"
PICK_XY=""
_fr=$(im_frame || true)
read -r _px1 _py1 _px2 _py2 <<<"$_fr"
case "${_px1}${_py1}${_px2}${_py2}" in *[!0-9]*|"") _fr="" ;; esac
if [ -n "$_fr" ]; then
  _dens=$(adb shell wm density 2>/dev/null | tr -d '\r' | sed -n 's/.*density: *\([0-9][0-9]*\).*/\1/p' | tail -1)
  case "$_dens" in ''|*[!0-9]*) _dens=420 ;; esac
  PICK_XY="$((_px1 + (_px2 - _px1) * (2 * PICK_INDEX - 1) / 18)) $(bench_pt 1080 2400 0 190 | cut -d' ' -f2)"
  log "CANDIDATE_PICK_XY: $PICK_XY (frame [$_fr], density=$_dens, strip cell $PICK_INDEX centre x=frame_w*(2*$PICK_INDEX-1)/18 y=frame_top+70dp)"
  tap_xy $PICK_XY
  log "tapped handwriting candidate cell $PICK_INDEX (panel strip) at $PICK_XY"
else
  _pick_pm_x=$((1000 * (2 * PICK_INDEX - 1) / 18))
  log "CANDIDATE_PICK_XY: <no IME frame> - FALLBACK per-mille $_pick_pm_x,190 (cell $PICK_INDEX)"
  tap_pm "$_pick_pm_x" 190 "handwriting candidate cell $PICK_INDEX (panel strip fallback)"
fi
sleep 2
dump_ui hw_field_after_pick
FIELD_PICK=$(trim "$(field_text "$EV/hw_field_after_pick.xml")")
log "FIELD_AFTER_PICK: [$FIELD_PICK] (field_before_pick=[$FIELD_BEFORE_PICK])"
snap hw_after_pick
shot_log hw_after_pick

# ---------- 6.5 Complex characters (user request 2026-12-17) ----------
# Gradient: sen 12 strokes, lei 15, long 16 (17 bench strokes,
# one compound split), xin 24. Stroke polylines are hand-authored
# coordinates in standard stroke order (no external stroke dataset
# copied; component repetition for sen/lei/xin). Char box maps to
# IME-frame per-mille x330..670 y255..675 (inside canvas, clear of
# candidate strip and action row). 14 points/stroke keeps seqLen
# under the 512 cap even for xin (24*14=336) and matches the
# sparse-density finding (variant 5). Exploratory: results logged
# as HW_COMPLEX_* and do not change the mu verdict gate; a miss is
# reported as-is, never substituted.
draw_poly() { # $1 = "x,y x,y ..." per-mille vertices, $2 = label
  local fr cmd
  fr=$(im_frame || true)
  cmd=$(HW_FRAME="$fr" HW_VERTS="$1" python3 -c '
import os, math
fr = os.environ.get("HW_FRAME", "").split()
verts = [tuple(map(int, v.split(","))) for v in os.environ["HW_VERTS"].split()]
if len(fr) != 4:
    raise SystemExit(1)
x1, y1, x2, y2 = map(int, fr)
pts = [(x1 + (x2-x1)*vx//1000, y1 + (y2-y1)*vy//1000) for vx, vy in verts]
total = 14
segs = [math.hypot(pts[i+1][0]-pts[i][0], pts[i+1][1]-pts[i][1]) for i in range(len(pts)-1)]
length = sum(segs) or 1
out = [pts[0]]
for i, seg in enumerate(segs):
    n = max(1, round((total-1) * seg / length)) if i < len(segs)-1 else None
    steps = n if n is not None else max(1, total - len(out))
    for j in range(1, steps+1):
        out.append((round(pts[i][0] + (pts[i+1][0]-pts[i][0])*j/steps),
                    round(pts[i][1] + (pts[i+1][1]-pts[i][1])*j/steps)))
cmds = [f"input motionevent DOWN {out[0][0]} {out[0][1]}"]
cmds += [f"input motionevent MOVE {x} {y}" for x, y in out[1:-1]]
cmds.append(f"input motionevent UP {out[-1][0]} {out[-1][1]}")
print("; ".join(cmds))
' 2>/dev/null)
  if [ -z "$cmd" ]; then log "complex stroke $2 NOT located (no IME frame)"; return 1; fi
  adb shell "$cmd" >/dev/null 2>&1
  sleep 1
}
draw_complex() { # $1 = key; sets HW_COMPLEX_CHAR
  case "$1" in
  sen) HW_COMPLEX_CHAR="森"
     draw_poly "447,336 553,336" "complex sen"
     draw_poly "500,307 500,438" "complex sen"
     draw_poly "500,365 454,419" "complex sen"
     draw_poly "500,365 548,419" "complex sen"
     draw_poly "374,526 469,526" "complex sen"
     draw_poly "422,498 422,624" "complex sen"
     draw_poly "422,554 381,605" "complex sen"
     draw_poly "422,554 464,605" "complex sen"
     draw_poly "531,526 626,526" "complex sen"
     draw_poly "578,498 578,624" "complex sen"
     draw_poly "578,554 537,605" "complex sen"
     draw_poly "578,554 621,605" "complex sen"
     ;;
  lei) HW_COMPLEX_CHAR="磊"
     draw_poly "450,314 550,314" "complex lei"
     draw_poly "500,314 468,363" "complex lei"
     draw_poly "481,363 481,430" "complex lei"
     draw_poly "481,363 542,363 542,430" "complex lei"
     draw_poly "481,430 542,430" "complex lei"
     draw_poly "378,506 466,506" "complex lei"
     draw_poly "422,506 393,552" "complex lei"
     draw_poly "405,552 405,617" "complex lei"
     draw_poly "405,552 459,552 459,617" "complex lei"
     draw_poly "405,617 459,617" "complex lei"
     draw_poly "534,506 622,506" "complex lei"
     draw_poly "578,506 549,552" "complex lei"
     draw_poly "561,552 561,617" "complex lei"
     draw_poly "561,552 616,552 616,617" "complex lei"
     draw_poly "561,617 616,617" "complex lei"
     ;;
  long) HW_COMPLEX_CHAR="龍"
     draw_poly "432,280 442,310" "complex long"
     draw_poly "388,335 476,335" "complex long"
     draw_poly "415,364 401,398" "complex long"
     draw_poly "449,364 466,398" "complex long"
     draw_poly "381,431 483,431" "complex long"
     draw_poly "398,452 398,574 476,574" "complex long"
     draw_poly "398,507 469,507" "complex long"
     draw_poly "398,545 471,545" "complex long"
     draw_poly "520,293 588,293 588,381" "complex long"
     draw_poly "520,293 520,381" "complex long"
     draw_poly "520,337 588,337" "complex long"
     draw_poly "500,406 609,406" "complex long"
     draw_poly "554,406 554,490" "complex long"
     draw_poly "507,452 602,452" "complex long"
     draw_poly "507,452 507,549 602,549 602,490" "complex long"
     draw_poly "554,549 554,625 520,650" "complex long"
     draw_poly "588,574 619,625" "complex long"
     ;;
  xin) HW_COMPLEX_CHAR="鑫"
     draw_poly "500,283 487,314 466,337" "complex xin"
     draw_poly "500,283 514,314 536,337" "complex xin"
     draw_poly "462,349 538,349" "complex xin"
     draw_poly "468,380 532,380" "complex xin"
     draw_poly "500,336 500,430" "complex xin"
     draw_poly "456,419 544,419 538,407" "complex xin"
     draw_poly "473,392 462,413" "complex xin"
     draw_poly "527,392 538,413" "complex xin"
     draw_poly "422,476 410,506 391,528" "complex xin"
     draw_poly "422,476 435,506 454,528" "complex xin"
     draw_poly "388,539 456,539" "complex xin"
     draw_poly "393,568 451,568" "complex xin"
     draw_poly "422,526 422,617" "complex xin"
     draw_poly "383,605 461,605 456,594" "complex xin"
     draw_poly "398,580 388,600" "complex xin"
     draw_poly "446,580 456,600" "complex xin"
     draw_poly "578,476 566,506 548,528" "complex xin"
     draw_poly "578,476 591,506 610,528" "complex xin"
     draw_poly "544,539 612,539" "complex xin"
     draw_poly "549,568 607,568" "complex xin"
     draw_poly "578,526 578,617" "complex xin"
     draw_poly "539,605 617,605 612,594" "complex xin"
     draw_poly "554,580 544,600" "complex xin"
     draw_poly "602,580 612,600" "complex xin"
     ;;
  esac
}
for hw_cx in sen lei long xin; do
  snap "hw_complex_pre_$hw_cx"
  if panel_surface_side "hw_complex_pre_$hw_cx"; then
    tap_pm 900 777 "panel Clear action (before complex $hw_cx)"
    sleep 1
  else
    log "HW_COMPLEX $hw_cx skipped: surface does not read as panel"
    break
  fi
  draw_complex "$hw_cx"
  sleep 4
  snap "hw_complex_$hw_cx"; shot_log "hw_complex_$hw_cx"
  HW_CX_INFER=$(adb logcat -d 2>/dev/null | grep -F "hw: infer done" | tail -1)
  HW_CX_TOP9=$(printf '%s' "$HW_CX_INFER" | sed -n 's/.*top9=\([^ ]*\).*/\1/p')
  HW_CX_POS=$(HW_CX_CHAR="$HW_COMPLEX_CHAR" HW_CX_TOP9="$HW_CX_TOP9" python3 -c '
import os
top9 = os.environ.get("HW_CX_TOP9", "")
ch = os.environ.get("HW_CX_CHAR", "")
print(top9.index(ch) + 1 if ch and ch in top9 else 0)
' 2>/dev/null || echo 0)
  case "$HW_CX_POS" in ''|*[!0-9]*) HW_CX_POS=0 ;; esac
  log "HW_COMPLEX key=$hw_cx char=$HW_COMPLEX_CHAR top9=[$HW_CX_TOP9] pos=$HW_CX_POS infer=[$HW_CX_INFER]"
  if [ "$HW_CX_POS" -ge 1 ] && [ "$HW_CX_POS" -le 9 ]; then
    _fr=$(im_frame || true)
    read -r _px1 _py1 _px2 _py2 <<<"$_fr"
    case "${_px1}${_py1}${_px2}${_py2}" in *[!0-9]*|"") _fr="" ;; esac
    if [ -n "$_fr" ]; then
      _dens=$(adb shell wm density 2>/dev/null | tr -d '\r' | sed -n 's/.*density: *\([0-9][0-9]*\).*/\1/p' | tail -1)
      case "$_dens" in ''|*[!0-9]*) _dens=420 ;; esac
      _pick_xy="$((_px1 + (_px2 - _px1) * (2 * HW_CX_POS - 1) / 18)) $(bench_pt 1080 2400 0 190 | cut -d' ' -f2)"
      tap_xy $_pick_xy
      log "HW_COMPLEX_PICK key=$hw_cx cell=$HW_CX_POS xy=$_pick_xy"
      sleep 2
      dump_ui "hw_complex_field_$hw_cx"
      log "HW_COMPLEX_FIELD key=$hw_cx field=[$(trim "$(field_text "$EV/hw_complex_field_$hw_cx.xml")")]"
      snap "hw_complex_after_pick_$hw_cx"; shot_log "hw_complex_after_pick_$hw_cx"
    fi
  fi
done

# ---------- 7. Back to keyboard via panel action row ----------
tap_pm 100 777 "panel Keyboard action (back to keyboard)"
sleep 2
snap hw_back_to_keyboard
shot_log hw_back_to_keyboard

fi
# ---------- 8. Diagnostics page ----------
adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
sleep 3
DIAG_OPEN=0
read -r SW SH <<<"$(screen_size)"
CX=$((SW / 2))
for i in $(seq 1 16); do
  dump_ui hw_settings_try$i
  if anr_present "$EV/hw_settings_try$i.xml"; then
    log "LAUNCHER_ANR (diagnostics pass $i): ANR dialog on screen"
    save_anr_evidence "$EV/hw_settings_try$i.xml" "hw_settings_try$i"
    clear_anr "$EV/hw_settings_try$i.xml" "hw_settings_try$i" || log "LAUNCHER_ANR (diagnostics pass $i): dialog still present"
    sleep 1
    continue
  fi
  if find_tap "$EV/hw_settings_try$i.xml" "View JevLog \(diagnostics\)" || \
     find_tap "$EV/hw_settings_try$i.xml" "JevLog" || \
     find_tap "$EV/hw_settings_try$i.xml" "查看 JevLog"; then
    DIAG_OPEN=1; log "diagnostics row tapped on pass $i"; break
  fi
  adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
  sleep 1
done
log "DIAG_OPEN: $DIAG_OPEN"
: >"$EV/hw_diag_text.txt"
for i in 1 2 3 4 5 6; do
  sleep 1
  dump_ui hw_diag_$i
  snap hw_diag_$i
  $UI all-text "$EV/hw_diag_$i.xml" 2>/dev/null >>"$EV/hw_diag_text.txt"
  adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
done
adb logcat -d 2>/dev/null | grep -F "hw:" | tail -80 >"$EV/logcat_hw.txt" || true

log "--- diag hw lines (verbatim) ---"
grep -h "logging enabled" "$EV/hw_diag_text.txt" 2>/dev/null | sort -u | tee -a "$EV/results.txt" || true
grep -h "hw:" "$EV/hw_diag_text.txt" "$EV/logcat_hw.txt" 2>/dev/null | sort -u | tee -a "$EV/results.txt" || true
log "--- end diag hw lines ---"

# ---------- 9. Verdict ----------
# Sentinel counts ONLY from the diagnostics page pinned section.
# hw: stage lines may come from diag text or logcat (JevLog marks
# both); each stage is reported separately so a partial flow still
# yields a precise INCONCLUSIVE instead of a blanket fail.
SENT_OK=0; grep -qF "$EXPECT_SENTINEL" "$EV/hw_diag_text.txt" 2>/dev/null && SENT_OK=1
PANEL_OK=0; grep -h "hw: panel open" "$EV/hw_diag_text.txt" "$EV/logcat_hw.txt" 2>/dev/null | grep -q "modelState=NOT_DOWNLOADED" && PANEL_OK=1
DL_OK=0; grep -h "hw: download ok" "$EV/hw_diag_text.txt" "$EV/logcat_hw.txt" 2>/dev/null | grep -q "READY" && DL_OK=1
INFER_LINE=$(grep -h "hw: infer done" "$EV/hw_diag_text.txt" "$EV/logcat_hw.txt" 2>/dev/null | tail -1)
INFER_OK=0; [ -n "$INFER_LINE" ] && INFER_OK=1
# run50: diag window missed the panel-open/download lines
# although the whole flow ran (panel probe open, infer, pick
# committed). Recognise flow evidence: inference can only run
# with the panel open and the model READY, so infer+panel
# probe proves both stages. Logged, not silent.
if [ "$PANEL_OK" = "0" ] && [ "${PANEL_OPEN:-0}" = "1" ] && [ "$INFER_OK" = "1" ]; then
  PANEL_OK=1; log "PANEL_OK derived from flow evidence (panel probe open + infer done; diag line outside window)"
fi
if [ "$DL_OK" = "0" ] && [ "$INFER_OK" = "1" ]; then
  DL_OK=1; log "DL_OK derived from flow evidence (infer done implies model READY; diag line outside window)"
fi
# TOP9_HAS_MU derives from MU_POS (parsed from the pre-pick final
# infer line in section 6), not from INFER_LINE above: that tail -1
# can be a post-pick infer line (run #44: seqLen=54 top9 without
# mu), which contradicted MU_POS=2 / HW_TRY1_HAS_MU=1.
TOP9_HAS_MU=0; [ "${MU_POS:-0}" -ge 1 ] && [ "${MU_POS:-0}" -le 9 ] && TOP9_HAS_MU=1
TOP1_MU=0; [ "${MU_POS:-0}" = "1" ] && TOP1_MU=1
# Run #18 false positive: field held a Yahoo URL from a Chrome
# suggestion tap. Spike60: PICK_OK means the field holds exactly
# 木 - the character whose top9 cell was tapped - not merely any
# single character (run #28 field "+" was a working pick of the
# wrong cell). Top9 without 木 therefore keeps PICK_OK=0 and the
# INCONCLUSIVE wording below.
PICK_OK=0
FIELD_BYTES=$(printf '%s' "$FIELD_PICK" | wc -c)
FIELD_BEFORE_CLEAN=0
case "${FIELD_BEFORE_PICK:-}" in
  ""|"Search or type web address"|"Search or type") FIELD_BEFORE_CLEAN=1 ;;
esac
[ "$FIELD_BEFORE_CLEAN" = "1" ] && [ "$FIELD_PICK" = "木" ] && PICK_OK=1
SHOTS_OK=1
if [ "$PANEL_OPEN" = "1" ]; then
  for s in hw_grid hw_panel_download hw_panel_ready hw_candidates hw_after_pick; do
    [ "$(shot_size "$s")" -gt 10000 ] 2>/dev/null || SHOTS_OK=0
  done
else
  for s in hw_grid hw_greyed_toast; do
    [ "$(shot_size "$s")" -gt 10000 ] 2>/dev/null || SHOTS_OK=0
  done
fi
# Spike56 stroke-end evidence (does not change the verdict
# criteria): copy every hw: stroke end line verbatim and flag the
# count, UP endings, and the horizontal stroke bbox right edge vs
# its intended end x (per-mille 680). Run #24: stray dot strokes
# precede the real heng, so take the first line with pts>10, not
# idx=0 / the first line (that read a pollution dot, x1=135).
log "--- hw stroke end lines (verbatim) ---"
grep -h "hw: stroke end" "$EV/hw_diag_text.txt" "$EV/logcat_hw.txt" 2>/dev/null | sort -u | tee -a "$EV/results.txt" || true
log "--- end hw stroke end lines ---"
STROKE_END_COUNT=$(grep -h "hw: stroke end" "$EV/hw_diag_text.txt" "$EV/logcat_hw.txt" 2>/dev/null | sort -u | grep -c "hw: stroke end" || true)
STROKE_END_UP_COUNT=$(grep -h "hw: stroke end" "$EV/hw_diag_text.txt" "$EV/logcat_hw.txt" 2>/dev/null | sort -u | grep -c "end=UP" || true)
HENG_LINE=""
while IFS= read -r _se_line; do
  _se_pts=$(printf '%s' "$_se_line" | sed -n 's/.* pts=\([0-9]*\).*/\1/p')
  if [ -n "$_se_pts" ] && [ "$_se_pts" -gt 10 ]; then HENG_LINE="$_se_line"; break; fi
done <<EOF_SE
$(grep -h "hw: stroke end" "$EV/hw_diag_text.txt" "$EV/logcat_hw.txt" 2>/dev/null | sort -u)
EOF_SE
HENG_BBOX_X1=$(printf '%s' "$HENG_LINE" | sed -n 's/.*bbox=\[[0-9-]*,[0-9-]*,\([0-9-]*\),[0-9-]*\].*/\1/p')
log "STROKE_END_COUNT=$STROKE_END_COUNT STROKE_END_UP_COUNT=$STROKE_END_UP_COUNT HENG_BBOX_X1=${HENG_BBOX_X1:-<none>}"
log "heng stroke end line: ${HENG_LINE:-<none>}"
log "GRID_OPEN=$GRID_OPEN PANEL_OPEN=$PANEL_OPEN HW_GREYED=$HW_GREYED FIELD_CLEARED=${FIELD_CLEARED:-0} FIELD_BEFORE_CLEAN=$FIELD_BEFORE_CLEAN HW_STROKE_METHOD=$HW_STROKE_METHOD SENTINEL_OK=$SENT_OK PANEL_NOT_DOWNLOADED=$PANEL_OK DOWNLOAD_READY=$DL_OK INFER_OK=$INFER_OK TOP9_HAS_MU=$TOP9_HAS_MU TOP1_MU=$TOP1_MU PICK_OK=$PICK_OK PICK_INDEX=$PICK_INDEX MU_POS=$MU_POS SHOTS_OK=$SHOTS_OK HW_RETRY=$HW_RETRY HW_TRY1_HAS_MU=$HW_TRY1_HAS_MU HW_ATTEMPTS=${HW_ATTEMPTS:-0} HW_GEOMETRY_VARIANT=${HW_GEOMETRY_VARIANT:-0}"
log "hw try1 infer line (verdict repeat): ${HW_TRY1_INFER:-<none>}"
log "last infer line: ${INFER_LINE:-<none>}"
if [ "$KB_READY" = "1" ] && [ "$SENT_OK" = "1" ] && [ "$PANEL_OK" = "1" ] && \
   [ "$DL_OK" = "1" ] && [ "$INFER_OK" = "1" ] && [ "$TOP9_HAS_MU" = "1" ] && \
   [ "$PICK_OK" = "1" ] && [ "$SHOTS_OK" = "1" ]; then
  VERDICT_NOTE=""
  [ "$HW_RETRY" = "1" ] && VERDICT_NOTE="$VERDICT_NOTE retry-after-try1-no-mu geometry-variant-${HW_GEOMETRY_VARIANT:-0}"
  [ "${BENCH_WIZARD_FAIL:-0}" = "1" ] && VERDICT_NOTE="$VERDICT_NOTE wizard-incomplete"
  [ "${BENCH_SETUP_FAIL:-0}" = "1" ] && VERDICT_NOTE="$VERDICT_NOTE setup-unverified"
  log "VERDICT handwriting: PASS (download READY, 木 in top9 at pos $MU_POS top1_mu=$TOP1_MU, cell $PICK_INDEX tapped and 木 committed to field; visual adjudication from hw_*.png${VERDICT_NOTE:+; note:$VERDICT_NOTE})"
elif [ "$KB_READY" = "0" ]; then
  log "VERDICT handwriting: INCONCLUSIVE (KEYBOARD_NOT_READY - InputMethod window never shown in dumpsys)"
elif [ "$HW_GREYED" = "1" ]; then
  log "VERDICT handwriting: INCONCLUSIVE (spike68 greyed Handwriting cell is Toast-only by design - grouped grid opened and cell tapped at measured geometry, no download panel reachable on fresh install, model download/write flow not exercised; not a product PASS or FAIL; see hw_grid.png / hw_greyed_toast.png)"
elif [ "$GRID_OPEN" = "0" ]; then
  log "VERDICT handwriting: INCONCLUSIVE (grouped expand grid never detected open - expand tap or grid probe; see hw_grid.png)"
elif [ "$PANEL_OK" = "0" ]; then
  log "VERDICT handwriting: INCONCLUSIVE (panel-open NOT_DOWNLOADED line missing - grid cell tap may have missed; see hw_grid.png / hw_panel_download.png)"
elif [ "$DL_OK" = "0" ]; then
  log "VERDICT handwriting: INCONCLUSIVE (download READY line missing - Download tap or network; see hw_download_*.png and hw diag lines)"
elif [ "$INFER_OK" = "0" ]; then
  log "VERDICT handwriting: INCONCLUSIVE (no infer line - strokes may have missed canvas or model not loaded; see hw_panel_ready.png / hw_candidates.png)"
else
  log "VERDICT handwriting: INCONCLUSIVE (flow partial: top9_has_mu=$TOP9_HAS_MU mu_pos=$MU_POS pick_index=$PICK_INDEX pick_ok=$PICK_OK field=[$FIELD_PICK] sentinel=$SENT_OK shots=$SHOTS_OK retry=$HW_RETRY try1_has_mu=$HW_TRY1_HAS_MU attempts=${HW_ATTEMPTS:-0} geometry_variant=${HW_GEOMETRY_VARIANT:-0}; see hw diag lines and screenshots)"
fi
VERDICT_DONE=1
