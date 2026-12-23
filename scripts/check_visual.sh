#!/usr/bin/env bash
# Check: visual gate (spike71, 2026-12-17). Hard gate born of a
# failure: run #47 judged only diag + the JEV panel shot, never
# screenshotted the settings pages and never looked at the
# keyboard on a white background; the user found the problems on
# a real device ("完全不行": old-Trime settings, test-input
# overlay pressing on settings with a blur band, glass vanishing
# on white). User rule: test it yourself first - a build with
# no visual evidence is NOT deliverable.
#
# This check only COLLECTS evidence and enforces completeness.
# It cannot judge layering. PASS here means "all required shots
# exist, are real PNGs and are mutually distinct"; the human
# adjudicator must then review every shot region by region
# against the v4 layout card
# (workspace/your_files/keyboard-layout-card/lingxi-keyboard-v4.png)
# and the design tokens, fill the VISUAL_REVIEW lines in
# results.txt, and attach the shots to the delivery report.
# Shots complete != layering approved. No shots = FAIL, never
# INCONCLUSIVE: missing evidence blocks delivery exactly like a
# product failure, whoever is at fault (bench geometry included
# - fix the bench and rerun, do not ship blind).
#
# Required shots (13, evidence/visual_*.png):
#   keyboard on 3 backgrounds: visual_kb_white / _color / _dark
#     (local HTML pages served by the runner over adb reverse;
#     the test-site fixture has no background parameter - only
#     preset/custom hash scenes - so backgrounds live here)
#   settings: visual_settings_home / visual_settings_glass
#   test-input overlay: visual_test_overlay
#   panels: visual_panel_grid / _jev / _handwriting / _ocr /
#           _emoji / _translate / _voice (capture as many as
#           reachable; an unreachable panel is a missing shot
#           and therefore FAIL, with the nav log saying why)
# A shot is invalid when missing, <15000 bytes, not a PNG, or
# byte-identical to another required shot (a missed tap that
# re-photographs the previous screen - the run #38 stale-frame
# lesson applied to screenshots).
#
# Coordinates: toolbar is 6 equal icons (grid/emoji/translate/
# voice/AI/hide, user screenshot 2026-12-17 + check_jev AI at
# x=750), centres x=83/250/417/583/750/917 per-mille, y=65.
# Grid cells measured run #43/#47 hw_grid.png: 4 columns,
# handwriting cell centre (139,313), OCR cell (375,313).
# Panel close = KEYCODE_BACK (spike68 return-unified: Back
# closes the panel, not the keyboard).
# No product source, persona text or keys in this script.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

VISUAL_PART="${VISUAL_PART:-all}"
case "$VISUAL_PART" in
  all) CHECK_NAME="visual"; REQUIRED="visual_kb_white visual_kb_color visual_kb_dark visual_number_white visual_number_color visual_settings_home visual_settings_glass visual_test_overlay visual_panel_grid visual_panel_jev visual_panel_handwriting visual_panel_ocr visual_panel_emoji visual_panel_translate visual_panel_voice"; DO_SETTINGS=1; DO_OVERLAY=1; DO_KB=1; DO_PANELS=1; DEFAULT_BUDGET=780 ;;
  kb) CHECK_NAME="visual_kb"; REQUIRED="visual_kb_white visual_kb_color visual_kb_dark visual_number_white visual_number_color visual_settings_home visual_settings_glass"; DO_SETTINGS=1; DO_OVERLAY=0; DO_KB=1; DO_PANELS=0; DEFAULT_BUDGET=540 ;;
  overlay) CHECK_NAME="visual_overlay"; REQUIRED="visual_test_overlay"; DO_SETTINGS=0; DO_OVERLAY=1; DO_KB=0; DO_PANELS=0; DEFAULT_BUDGET=240 ;;
  panels) CHECK_NAME="visual_panels"; REQUIRED="visual_panel_grid visual_panel_jev visual_panel_handwriting visual_panel_ocr visual_panel_emoji visual_panel_translate visual_panel_voice"; DO_SETTINGS=0; DO_OVERLAY=0; DO_KB=0; DO_PANELS=1; DEFAULT_BUDGET=720 ;;
  *) echo "unknown VISUAL_PART=$VISUAL_PART" >&2; exit 2 ;;
esac
log ""
log "=== CHECK $CHECK_NAME (spike71 visual gate part=$VISUAL_PART: no shots, no delivery) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.139 (20270228)}"
log "expected version: $EXPECT_VERSION (sentinel itself is judged by the diag checks; visual does not fake it)"

# Run #53: visual ate the whole 50-min job (emoji segment) -
# every consent/focus dump burned 3 idle attempts and blind
# backs leaked to the launcher, so later segments navigated
# the launcher search page. Hard segment budget + 1-attempt
# dumps (callers retry at segment level) keep visual inside
# its slice; run_checks also wraps each check in timeout.
export DUMP_ATTEMPTS=1
VISUAL_START=$(date +%s)
VISUAL_BUDGET_S="${VISUAL_BUDGET_S:-$DEFAULT_BUDGET}"
CHROME_PKG="com.android.chrome"
ALL_REQUIRED="visual_kb_white visual_kb_color visual_kb_dark visual_number_white visual_number_color visual_settings_home visual_settings_glass visual_test_overlay visual_panel_grid visual_panel_jev visual_panel_handwriting visual_panel_ocr visual_panel_emoji visual_panel_translate visual_panel_voice"
MIN_BYTES=15000

VERDICT_DONE=0
TMPD=""
HTTP_PID=""
BG_PORT=18765
case "$VISUAL_PART" in kb) BG_PORT=18765 ;; overlay) BG_PORT=18766 ;; panels) BG_PORT=18767 ;; esac
cleanup_visual() {
  [ -n "$HTTP_PID" ] && kill "$HTTP_PID" >/dev/null 2>&1
  adb reverse --remove tcp:$BG_PORT >/dev/null 2>&1
  [ -n "$TMPD" ] && rm -rf "$TMPD"
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT $CHECK_NAME: FAIL (script aborted before verdict section; visual evidence incomplete - no shots, no delivery; see log above)"
}
trap cleanup_visual EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400; log "screen_size unparsable, assuming ${SW}x${SH}" ;; esac
CX=$((SW / 2))
log "screen ${SW}x${SH}"

shot() { # $1 = basename (visual_*)
  snap "$1"
  local f="$EV/$1.png" bytes=0 sha="none"
  [ -f "$f" ] && bytes=$(wc -c <"$f")
  [ -f "$f" ] && sha=$(sha256sum "$f" 2>/dev/null | cut -d' ' -f1)
  log "VISUAL_SHOT $1.png bytes=$bytes sha256=$sha"
}

# IME frame "x1 y1 x2 y2"; falls back to measured geometry
# (frame top 1436/2400) when imframe.py is absent or the parse
# fails, and says so - a silent fallback would hide bench rot.
FRAME_FALLBACK_LOGGED=0
ime_frame_v() {
  # Run #52: no geometry fallback. The fallback frame always looked
  # on-screen, so kb_visible passed while the real frame was
  # off-screen (0,2568,1080,3616) or unparsable. Empty = unknown,
  # callers retry; taps no longer use the frame at all (bench_pt).
  if [ -f "$ROOT/scripts/imframe.py" ]; then
    adb shell dumpsys window windows 2>/dev/null | python3 "$ROOT/scripts/imframe.py" 2>/dev/null
  fi
}

tap_pm() { # $1=x per-mille $2=y per-mille $3=label
  # Run #52: bottom-anchored reference-frame point (lib bench_pt);
  # live-frame per-mille tapped y=2636 off-screen for the grid.
  # Run #60: over the overlay host the keyboard/panel sits at
  # the screen top (kb_top_est~94); map frame per-mille through
  # the located keyboard top when it is not bottom-anchored.
  local xy
  if [ -n "${KB_TOP_EST:-}" ] && [ "$KB_TOP_EST" -lt $((SH / 2)) ]; then
    xy="$((SW * $1 / 1000)) $((KB_TOP_EST + 964 * SH / 2400 * $2 / 1000))"
  else
    xy=$(bench_pt "$SW" "$SH" "$1" "$2")
  fi
  # shellcheck disable=SC2086
  tap_xy $xy
  log "tapped $3 at $xy (per-mille $1,$2 bottom-anchored, live frame [$(ime_frame_v)])"
}

# --- run #53 state isolation ---
# Back is only ever sent while the intended target package is
# foreground. A blind back in Chrome exits to the launcher
# search page; in settings it exits the app. Both happened in
# run #53 and every later segment then photographed the
# launcher while probes chased uniform bands there.
back_guarded() { # $1 = target package, $2 = label
  local fg; fg=$(fg_package)
  if [ "$fg" != "$1" ]; then
    log "back SKIPPED ($2): fg=$fg != target $1 - no leak"
    return 1
  fi
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
  log "back sent ($2, fg was $1, now fg=$(fg_package))"
}
wait_fg() { # $1 = package, $2 = label; 0 when foreground
  local i fg
  for i in 1 2 3 4 5 6; do
    fg=$(fg_package)
    [ "$fg" = "$1" ] && { log "fg verified $1 ($2, pass $i)"; return 0; }
    sleep 2
  done
  log "fg NOT $1 after wait ($2, fg=$(fg_package))"
  return 1
}
deadline_ok() { # $1 = segment label; 1 when budget exhausted
  local el=$(( $(date +%s) - VISUAL_START ))
  if [ "$el" -ge "$VISUAL_BUDGET_S" ]; then
    log "VISUAL_SEGMENT_TIMEOUT segment=$1 elapsed=${el}s budget=${VISUAL_BUDGET_S}s - skipping to validation, remaining shots count missing"
    return 1
  fi
  log "visual segment $1 elapsed=${el}s/${VISUAL_BUDGET_S}s fg=$(fg_package)"
  return 0
}

# Consent-dialog state isolation (run #52): the overlay segment
# accidentally triggered a JEV capture, the system consent dialog
# sat over the shot, the marker accepted "Test input" text behind
# it, and the unapproved dialog poisoned the later jev check
# (capture unavailable). Detect, cancel, and never count a shot
# taken under it.
consent_up() { # $1 = dump basename
  dump_ui "$1"
  [ -s "$EV/$1.xml" ] && $UI find-text "$EV/$1.xml" "Start recording or casting|Start now" >/dev/null 2>&1
}
cancel_consent() { # $1 = label
  if consent_up "visual_consent_$1"; then
    if find_tap "$EV/visual_consent_$1.xml" "^(Cancel|取消)$"; then
      log "consent dialog cancelled ($1, dump tap)"
    else
      tap_xy $((SW * 270 / 1000)) $((SH * 665 / 1000))
      log "consent dialog cancelled ($1, geometry Cancel)"
    fi
    sleep 2
    return 0
  fi
  return 1
}
reset_ime_state() { # $1 = label, $2 = target package (default Chrome)
  # Run #53: no consent dumps here (3 idle attempts each, the
  # main time sink) and no blind back. Hide keyboard/panel
  # with one guarded back only when the screenshot probe
  # proves the keyboard surface is up in the target app.
  local target="${2:-$CHROME_PKG}"
  adb shell cmd statusbar collapse >/dev/null 2>&1
  snap "visual_reset_$1"
  if kb_visible "visual_reset_$1"; then
    back_guarded "$target" "reset_$1" || true
  else
    log "ime state reset ($1): keyboard surface not up, no back (fg=$(fg_package))"
  fi
  log "ime state reset ($1): fg=$(fg_package) frame=[$(ime_frame_v)]"
}

back_key() { back_guarded "$PKG" "settings"; }

scroll_down() { adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1; sleep 1; }
scroll_up() { adb shell input swipe "$CX" $((SH / 3)) "$CX" $((SH * 3 / 4)) 400 >/dev/null 2>&1; sleep 1; }
scroll_to_top() {
  # Run #68: never swipe the launcher (home dismiss leaked
  # there, then scroll_to_top swiped it). Settings only.
  if [ "$(fg_package)" != "$PKG" ]; then
    log "settings scroll-to-top SKIPPED ($1): fg=$(fg_package) not $PKG"
    return 1
  fi
  local n; for n in 1 2 3; do scroll_up; done; log "settings scrolled toward top ($1)"
}

settings_to_root() {
  # run50: first launch landed on the notification shade /
  # launcher (fg=nexuslauncher) and blind back presses never
  # recovered. Collapse the shade, relaunch every pass, and
  # only press back while our own package is foreground.
  local i
  for i in 1 2 3 4 5 6 7 8; do
    adb shell cmd statusbar collapse >/dev/null 2>&1
    adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
    sleep 4
    # Foreground verification (run #68): am start returning
    # is not proof; a launcher/ANR landing must not be read
    # as settings root. Wait briefly for our package, else
    # relaunch next pass without dump/back on the launcher.
    if [ "$(fg_package)" != "$PKG" ]; then
      local w
      for w in 1 2 3; do
        sleep 2
        [ "$(fg_package)" = "$PKG" ] && break
      done
    fi
    if [ "$(fg_package)" != "$PKG" ]; then
      log "settings root pass $i: fg=$(fg_package) not $PKG after relaunch+wait - relaunching"
      continue
    fi
    dump_ui "visual_root$i"
    if anr_present "$EV/visual_root$i.xml"; then
      log "LAUNCHER_ANR (visual settings pass $i)"; clear_anr "$EV/visual_root$i.xml" "visual_root$i" || true; continue
    fi
    if settings_root_ok "$EV/visual_root$i.xml"; then
      log "settings root confirmed on pass $i (fg=$(fg_package))"; return 0
    fi
    log "settings root pass $i not confirmed (fg=$(fg_package))"
    if [ "$(fg_package)" = "$PKG" ]; then back_key; fi
  done
  log "settings root NOT confirmed after 8 passes (fg=$(fg_package)) - continuing, shots will show the truth"
  return 1
}

# Search downward for a settings row and tap it. $1=regex $2=label
find_row_scroll() {
  local i
  for i in $(seq 1 16); do
    dump_ui "visual_row_$2_$i"
    if anr_present "$EV/visual_row_$2_$i.xml"; then
      clear_anr "$EV/visual_row_$2_$i.xml" "visual_row_$2_$i" || true; continue
    fi
    if find_tap "$EV/visual_row_$2_$i.xml" "$1"; then
      log "settings row '$2' tapped on pass $i (pattern: $1)"; sleep 2; return 0
    fi
    scroll_down
  done
  log "settings row '$2' NOT found in 16 downward passes (pattern: $1)"
  return 1
}

dump_has() { # $1=basename $2=regex
  dump_ui "$1"
  $UI find-text "$EV/$1.xml" "$2" >/dev/null 2>&1
}


# ---------- run #48 navigation markers ----------
# Run #48 root causes, all bench-side: (1) the background-page
# input sits at the screen bottom, but focus_input tapped above
# the (retained, hidden) IME frame and never verified the
# keyboard actually rose - kb/grid/handwriting shots had no
# keyboard at all; (2) the Glass row search matched the
# "(glass theme)" subtitle of the Swipe-up symbols row;
# (3) settings_to_root accepted the Keyboard style subpage as
# home (its title matches a home marker), so the overlay shot
# was that subpage; (4) panel taps were never marker-checked,
# so translate/voice re-photographed the emoji panel and the
# OCR taps wandered into another app. Every navigation step
# below now verifies a marker before the shot counts, retries
# once with a different coordinate/route, and records
# VISUAL_NAV_FAIL <shot> reason=... which the validation
# section treats as a bad shot even when the PNG is distinct.
NAV_FAIL=""
nav_fail() { # $1 = shot basename, $2 = reason
  case " $NAV_FAIL " in *" $1:"*) ;; *) NAV_FAIL="$NAV_FAIL $1:$2" ;; esac
  log "VISUAL_NAV_FAIL $1 reason=$2 (shot kept as evidence; gate counts it bad)"
}

shot_sha_of() { sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1; }

# Run #58 deep-dive helpers. Host wake-up failed with dumps
# returning null-root (DUMP_ATTEMPTS=1) while the overlay was
# in fact opening: the script read "marker missing", sent a
# blind back that dismissed the overlay, then re-opened via
# overflow where TestInputPanel.show() early-returns when
# already visible (no requestFocus/showSoftInput), leaving
# the keyboard down; the field tap then lifted the field
# 2185->1032 while screencap went uniform grey. Evidence
# first: sequence shots, EditText dump measurement, IME
# onWindowShown logcat around every host tap.
dump_ok() { [ -s "$EV/$1.xml" ] && grep -q '<hierarchy' "$EV/$1.xml"; }
host_dump() { # $1 = basename; 3 attempts, never 1 (run58)
  DUMP_ATTEMPTS=3 dump_ui "$1"
  dump_ok "$1"
}
seq_shot() { # $1 = label
  snap "visual_host_seq_$1"
  local f="$EV/visual_host_seq_$1.png" bytes=0
  [ -f "$f" ] && bytes=$(wc -c <"$f")
  log "HOST_SEQ $1 shot=visual_host_seq_$1.png bytes=$bytes sha256=$(shot_sha_of "visual_host_seq_$1") fg=$(fg_package) frame=[$(ime_frame_v)]"
}
edit_nodes_log() { # $1 = dump basename, $2 = label
  if dump_ok "$1"; then
    $UI edit-nodes "$EV/$1.xml" 2>/dev/null | while IFS= read -r ln; do
      log "HOST_EDIT $2 $ln"
    done
  else
    log "HOST_EDIT $2 dump $1 empty/unreadable - no EditText measurement"
  fi
}
ime_log_tail() { # $1 = label
  adb logcat -d 2>/dev/null | grep -E "onWindowShown|onWindowHidden|onStartInput|onFinishInput|hideSoftInput|showSoftInput" | tail -8 | while IFS= read -r ln; do
    log "HOST_IMELOG $1 $ln"
  done
}

# pngprobe band stats, screen per-mille coords.
# probe_stat SHOT X0 Y0 X1 Y1 FIELD(stdev|blue|mean|white)
probe_stat() {
  local out
  out=$(python3 "$ROOT/scripts/pngprobe.py" "$EV/$1.png" \
    $((SW * $2 / 1000)) $((SH * $3 / 1000)) \
    $((SW * $4 / 1000)) $((SH * $5 / 1000)) 2>/dev/null)
  log "probe $1 band=$2,$3,$4,$5: ${out:-<failed>}"
  printf '%s' "$out" | sed -n "s/.*$6=\\([0-9.]*\\).*/\\1/p"
}

# Multi-band probe: one PNG decode for several bands
# (pngprobe run53). Args: SHOT then x0 y0 x1 y1 per-mille
# quadruples; echoes one stats line per band.
probe_bands() {
  local shot="$1"; shift
  local args=()
  while [ $# -ge 4 ]; do
    args+=($((SW * $1 / 1000)) $((SH * $2 / 1000)) $((SW * $3 / 1000)) $((SH * $4 / 1000)))
    shift 4
  done
  python3 "$ROOT/scripts/pngprobe.py" "$EV/$shot.png" "${args[@]}" 2>/dev/null
}
band_field() { # $1 = stats line, $2 = field
  printf '%s' "$1" | sed -n "s/.*$2=\([0-9.]*\).*/\1/p"
}

# Keyboard really visible? Frame height alone lies: dumpsys
# keeps the last IME frame (0,1436,1080,2400) while hidden
# (run #48). The blue return key (bottom-right, screen
# x850..990 y875..940 per-mille) is the pixel marker:
# calibrated run #48 glide_english blue=0.750, white/color/
# dark background pages without keyboard blue=0.000/0.234/
# 0.000, grid and handwriting panel blue=0.000.
kb_visible() { # $1 = shot basename already snapped
  # Run #60: frame+image dual evidence (lib kb_locate_shot).
  # Bottom-band probes read uniform plate 245 over the top-host
  # keyboard and rejected it 8x; the blue-key locate sees it at
  # any height, frame_onscreen corroborates in the log.
  kb_locate_shot "$1" "$SH"
}

# Frame-relative probe bands (run60): marker bands were screen
# per-mille calibrated on the bottom keyboard (top=1436/2400).
# Convert through KB_TOP_EST so the same bands land on the
# top-host panel. Args like probe_bands but y in frame
# per-mille of the 964@2400 reference height.
probe_bands_frame() {
  local shot="$1"; shift
  local top="${KB_TOP_EST:-$((SH - 964 * SH / 2400))}" args=()
  while [ $# -ge 4 ]; do
    args+=($((SW * $1 / 1000)) $((top + 964 * SH / 2400 * $2 / 1000)) $((SW * $3 / 1000)) $((top + 964 * SH / 2400 * $4 / 1000)))
    shift 4
  done
  python3 "$ROOT/scripts/pngprobe.py" "$EV/$shot.png" "${args[@]}" 2>/dev/null
}

# Grid marker: empty glass band right of the second group row
# (run #43/#48 hw_grid stdev=0; keyboard there stdev=37).
grid_visible() { # $1 = shot basename
  # Run #53: launcher search page also reads empty-band
  # stdev=0 mean=239 and open_grid accepted it as the grid,
  # then tapped handwriting/OCR cells on the launcher.
  # Real grid (run49/50): empty band mean 241-245 stdev 0-1
  # AND card-row band y700..750 stdev 30-31. Launcher card
  # band stdev=12, emoji/ocr/hw panels 0-19, keyboard 12-17.
  local lines l1 l2 sd mn sd2
  lines=$(probe_bands_frame "$1" 500 481 944 637 55 254 944 378)
  l1=$(printf '%s\n' "$lines" | sed -n 1p); l2=$(printf '%s\n' "$lines" | sed -n 2p)
  log "probe $1 gridband: ${l1:-<failed>} cardband: ${l2:-<failed>}"
  sd=$(band_field "$l1" stdev); mn=$(band_field "$l1" mean); sd2=$(band_field "$l2" stdev)
  # Run #54 real-image calibration: true grid empty=245/0,
  # card=246/31 (run49; run48 245/0+245/28); keyboard
  # empty=217/42, card=231/17; blank page empty=255/0,
  # card=255/0. Card>=25 rejects both impostors with margin.
  log "grid_visible $1: empty-band stdev=${sd:-<none>} mean=${mn:-<none>} card-band stdev=${sd2:-<none>} (need stdev<8, 235<=mean<=250, card stdev>=25)"
  [ -n "$sd" ] && [ "$sd" -lt 8 ] && [ -n "$mn" ] && [ "$mn" -ge 235 ] && [ "$mn" -le 250 ] && \
    [ -n "$sd2" ] && [ "$sd2" -ge 25 ]
}

# Handwriting panel marker: blank canvas band screen
# y700..750 per-mille (run #48 hw_panel_download stdev=0
# mean=246; grid stdev=23, keyboard stdev=12 there). The old
# y680..800 band now contains title/hint/download text and
# read stdev=32 on the open panel.
hw_panel_visible() { # $1 = shot basename
  # Run49/50 real panel: canvas band stdev 1-2, grid band
  # stdev 2, bottom key band stdev 32. Grid/OCR bottom band
  # stdev 1-3, launcher canvas stdev=12. Composite rejects
  # all three run53 impostors.
  local lines l1 l2 l3 sd sdg sdb wh bl
  lines=$(probe_bands_frame "$1" 55 254 944 378 500 481 944 637 850 688 990 850)
  l1=$(printf '%s\n' "$lines" | sed -n 1p); l2=$(printf '%s\n' "$lines" | sed -n 2p); l3=$(printf '%s\n' "$lines" | sed -n 3p)
  log "probe $1 canvas: ${l1:-<failed>} gridband: ${l2:-<failed>} bottom: ${l3:-<failed>}"
  sd=$(band_field "$l1" stdev); sdg=$(band_field "$l2" stdev); sdb=$(band_field "$l3" stdev)
  wh=$(band_field "$l1" white); bl=$(band_field "$l2" blue)
  # Run #67: fresh install = model-not-downloaded handwriting
  # panel. Canvas blank (stdev=1 white=1.00) but the download
  # affordance fills the grid band (stdev=34 blue=0.106), so
  # the old grid-band<8 test rejected the open panel, the
  # retry/close cycle tapped the panel for ~300s and the
  # segment timed out. That state IS the handwriting panel
  # evidence; accept it. Grid canvas stdev=28 and keyboard
  # canvas stdev=17 still reject both impostors.
  log "hw_panel_visible $1: canvas stdev=${sd:-<none>} white=${wh:-<none>} grid-band stdev=${sdg:-<none>} blue=${bl:-<none>} bottom stdev=${sdb:-<none>} (need canvas<8 + bottom>=20 + (grid-band<8 or not-downloaded white>=0.95+blue>=0.05))"
  [ -n "$sd" ] && [ "$sd" -lt 8 ] && [ -n "$sdb" ] && [ "$sdb" -ge 20 ] && \
    { { [ -n "$sdg" ] && [ "$sdg" -lt 8 ]; } || \
      { [ -n "$wh" ] && awk "BEGIN{exit !($wh>=0.95)}" && \
        [ -n "$bl" ] && awk "BEGIN{exit !($bl>=0.05)}"; }; }
}

# A panel/grid surface (not the keyboard, not the bare white
# host page) occupies the IME frame. Run #67: close_panel read
# "no grid + Chrome host text in dump" and refocus-tapped the
# bottom-input geometry INTO the open handwriting panel four
# times per cycle; the keyboard never returned and every
# later panel burned its budget the same way. Spike68 unified
# return: Back closes the panel. This probe gates that back
# so it is never sent at the bare host page (run53 leak):
# white page frame band mean=255 stdev=0; grid mean=241,
# hw panel mean=229 stdev=34.
panel_surface_up() { # $1 = shot basename
  local line mn sd
  line=$(probe_bands_frame "$1" 500 481 944 637)
  mn=$(band_field "$line" mean); sd=$(band_field "$line" stdev)
  log "panel_surface_up $1: frame-band mean=${mn:-<none>} stdev=${sd:-<none>} (panel/grid mean<=250; bare white page mean=255)"
  [ -n "$mn" ] && [ "$mn" -le 250 ]
}

# Settings root, strictly: the home title plus a home section.
# is_settings_home alone false-positives on the Keyboard style
# subpage (run #48 overlay shot); never accept a subpage title
# as root.
settings_root_ok() { # $1 = dump file
  [ -f "$1" ] || return 1
  if $UI find-text "$1" "^Keyboard style$|^Swipe-up symbols$|^Glass texture$" >/dev/null 2>&1 && \
     ! $UI find-text "$1" "Appearance" >/dev/null 2>&1; then
    return 1
  fi
  $UI find-text "$1" "Appearance" >/dev/null 2>&1 && \
    $UI find-text "$1" "Keyboard style|Schemata|Candidates window" >/dev/null 2>&1
}


# ---------- navigation (skipped in validate-only mode) ----------
nav_all() {
  if [ "$DO_SETTINGS" = "1" ]; then
  deadline_ok settings || return 0
  # ----- 1a. Settings: home, glass page -----
  HOME_OK=0
  for home_try in 1 2 3; do
    settings_to_root || true
    # Relaunch foreground verification (run #68): never
    # dismiss/scroll/shoot unless our package is really
    # foreground; a launcher landing relaunches next try.
    if ! wait_fg "$PKG" "home_try$home_try"; then
      log "settings home try $home_try: fg=$(fg_package) not $PKG after relaunch - retrying"
      adb shell cmd statusbar collapse >/dev/null 2>&1
      continue
    fi
    # Run #67: the readiness gate leaves the test-input
    # overlay + keyboard up over settings; the root dump
    # still contains Appearance behind the sheet, so the
    # marker passed and settings_home was byte-identical
    # to gate_keyboard. Dismiss overlay/keyboard first and
    # require both gone before the shot counts.
    # Run #68: "Test input" alone is NOT the overlay - the
    # toolbar test_input action carries that content-desc
    # on the bare root, so the dismiss loop kept backing
    # after the keyboard was already down and exited to
    # the launcher on all three tries (kb blue_n=0, back
    # sent, fg=nexuslauncher). The sheet-only marker is
    # its input hint "Type text" (same pair the gate uses).
    for dismiss_try in 1 2 3; do
      [ "$(fg_package)" = "$PKG" ] || break
      dump_ui visual_home_dump
      snap visual_home_probe
      if kb_visible visual_home_probe || \
         $UI find-text "$EV/visual_home_dump.xml" "Type text|输入文本" >/dev/null 2>&1; then
        log "settings home try $home_try: overlay/keyboard still up (dismiss $dismiss_try) - guarded back"
        back_guarded "$PKG" "home_dismiss$dismiss_try" || break
        sleep 1
        if [ "$(fg_package)" != "$PKG" ]; then
          log "settings home try $home_try: dismiss back left the app (fg=$(fg_package)) - stopping dismiss, relaunch next try"
          break
        fi
      else
        break
      fi
    done
    if [ "$(fg_package)" != "$PKG" ]; then
      log "settings home try $home_try: fg=$(fg_package) not $PKG before shot - relaunching, no scroll/shot on launcher"
      adb shell cmd statusbar collapse >/dev/null 2>&1
      continue
    fi
    scroll_to_top home
    sleep 1
    dump_ui visual_home_dump
    snap visual_home_probe
    if [ "$(fg_package)" = "$PKG" ] && \
       settings_root_ok "$EV/visual_home_dump.xml" && \
       ! kb_visible visual_home_probe && \
       ! $UI find-text "$EV/visual_home_dump.xml" "Type text|输入文本" >/dev/null 2>&1; then
      log "settings home marker seen on try $home_try (fg=settings, Appearance + home rows, overlay/keyboard down)"
      HOME_OK=1; break
    fi
    log "settings home marker missing on try $home_try (fg=$(fg_package)) - relaunching"
    adb shell cmd statusbar collapse >/dev/null 2>&1
  done
  if [ "$HOME_OK" != "1" ]; then
    nav_fail visual_settings_home "settings-root-marker-missing"
    $UI all-text "$EV/visual_home_dump.xml" 2>/dev/null | head -20 | \
      while IFS= read -r ln; do log "home dump text: $ln"; done
  fi
  shot visual_settings_home

  # Glass texture lives under Keyboard style (run #48 shot of
  # that page shows the row). Match the exact row title only:
  # a bare "Glass" pattern hits the "(glass theme)" subtitle
  # of the Swipe-up symbols row first (run #48 wrong page).
  GLASS_OK=0
  for glass_try in 1 2; do
    settings_to_root || true
    scroll_to_top "glass_try$glass_try"
    if find_row_scroll "Keyboard style|键盘样式" kbstyle; then
      sleep 1
      if find_row_scroll "Glass texture|玻璃质感|玻璃纹理" glass; then
        sleep 2
        dump_ui visual_glass_dump
        if $UI find-text "$EV/visual_glass_dump.xml" "Glass texture|玻璃质感" >/dev/null 2>&1 && \
           $UI find-text "$EV/visual_glass_dump.xml" "Transparency|Blur|Frost|Opacity|透明|模糊|磨砂" >/dev/null 2>&1; then
          GLASS_OK=1
          log "glass page marker seen on try $glass_try (title + transparency/blur/frost controls)"
          break
        fi
        log "glass try $glass_try: row tapped but glass page marker NOT seen - backing out and retrying"
        $UI all-text "$EV/visual_glass_dump.xml" 2>/dev/null | head -20 | \
          while IFS= read -r ln; do log "glass dump text: $ln"; done
        back_key
      else
        log "glass try $glass_try: Glass texture row not found under Keyboard style (scrolled 16 passes)"
      fi
    else
      log "glass try $glass_try: Keyboard style row not found from settings root"
    fi
  done
  log "GLASS_NAV_OK=$GLASS_OK"
  [ "$GLASS_OK" = "1" ] || nav_fail visual_settings_glass "glass-texture-page-marker-missing"
  shot visual_settings_glass
  fi

  if [ "$DO_OVERLAY" = "1" ]; then
  deadline_ok overlay || return 0
  # Test-input overlay (run #52 rewrite): overflow menu first,
  # keyboard-icon entry second, up to two tries. A shot under the
  # system consent dialog or on a settings subpage (JEV/Schemata)
  # is rejected, the dialog cancelled, and the route retried -
  # run #52 accepted "Test input" text behind the consent dialog.
  # Only the input hint node is tapped, never the title (its
  # clickable ancestor centre can land on the keyboard toolbar).
  OVERLAY_OK=0
  for overlay_try in 1 2; do
    settings_to_root || true
    scroll_to_top overlay
    tap_xy $((SW - 60)) $((SH * 85 / 1000))
    log "overlay try $overlay_try: tapped overflow at $((SW - 60)),$((SH * 85 / 1000))"
    sleep 2
    dump_ui visual_overlay_menu
    $UI all-text "$EV/visual_overlay_menu.xml" 2>/dev/null >"$EV/visual_overlay_menu_text.txt" || true
    while IFS= read -r ln; do log "overlay menu text: $ln"; done <"$EV/visual_overlay_menu_text.txt"
    if find_tap "$EV/visual_overlay_menu.xml" "测试输入|Test input|TestInput"; then
      log "overlay entry tapped from overflow menu"; sleep 2
    else
      log "overlay entry not in overflow menu; dismissing menu, trying keyboard icon entry"
      back_key
      settings_to_root || true
      tap_xy $((SW * 832 / 1000)) $((SH * 85 / 1000))
      log "overlay try $overlay_try: tapped keyboard icon at $((SW * 832 / 1000)),$((SH * 85 / 1000))"
      sleep 3
    fi
    if cancel_consent "overlay_try$overlay_try"; then
      log "overlay try $overlay_try: consent dialog was up - cancelled, retrying route"
      back_key
      continue
    fi
    dump_ui visual_overlay_dump
    if $UI find-text "$EV/visual_overlay_dump.xml" "^Schemata$|^JEV$" >/dev/null 2>&1 && \
       ! $UI find-text "$EV/visual_overlay_dump.xml" "Test input|测试输入" >/dev/null 2>&1; then
      log "overlay try $overlay_try: landed on settings subpage, not overlay - backing out"
      back_key
      continue
    fi
    # Run #53: tapping the input hint raised the keyboard
    # over the sheet - dump marker passed while the shot was
    # settings+keyboard with the sheet hidden behind glass.
    # Evidence shot is the sheet itself, keyboard down.
    dump_ui visual_overlay_dump2
    snap visual_overlay_probe
    if kb_visible visual_overlay_probe; then
      log "overlay try $overlay_try: keyboard covers sheet - hiding with guarded back"
      back_guarded "$PKG" "overlay_hide_kb" || true
      sleep 1
      dump_ui visual_overlay_dump2
      snap visual_overlay_probe
    fi
    if [ "$(fg_package)" = "$PKG" ] && ! kb_visible visual_overlay_probe && \
       $UI find-text "$EV/visual_overlay_dump2.xml" "Test input|测试输入" >/dev/null 2>&1 && \
       $UI find-text "$EV/visual_overlay_dump2.xml" "Text|Number|Password|文本|数字|密码" >/dev/null 2>&1; then
      OVERLAY_OK=1; log "overlay marker seen (fg=settings, title + type pills, keyboard down, sheet visible)"
      break
    fi
    log "overlay marker NOT seen on try $overlay_try (fg=$(fg_package))"
    $UI all-text "$EV/visual_overlay_dump2.xml" 2>/dev/null | head -20 | \
      while IFS= read -r ln; do log "overlay dump text: $ln"; done
    back_key
  done
  log "OVERLAY_NAV_OK=$OVERLAY_OK"
  [ "$OVERLAY_OK" = "1" ] || nav_fail visual_test_overlay "overlay-marker-missing-or-consent"
  shot visual_test_overlay
  reset_ime_state after_overlay "$PKG"
  fi

  # ----- 2. Keyboard on three backgrounds (local pages) -----
  TMPD=$(mktemp -d)
  for bg in white color dark; do
    case "$bg" in
      white) css="background:#ffffff;color:#111" ;;
      color) css="background:repeating-linear-gradient(45deg,#e63b2e 0 120px,#f59e0b 120px 240px,#0e9594 240px 360px,#2563eb 360px 480px,#7c3aed 480px 600px);color:#fff" ;;
      dark)  css="background:#0b0e14;color:#e8eaed" ;;
    esac
    cat >"$TMPD/$bg.html" <<EOF
<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">
<title>visual-$bg</title>
<body style="margin:0;height:100vh;$css;font-family:sans-serif">
<div style="padding:28px;font-size:26px">visual background: $bg</div>
<input id="inp" placeholder="tap to type" autocomplete="off" autocapitalize="off" style="position:fixed;left:12px;right:12px;bottom:18px;height:52px;font-size:20px;padding:0 12px">
</body>
EOF
  done
  # Run #56: panels get their own page with a TOP-anchored input.
  # The bottom-fixed input + Chrome viewport resize + autofill
  # strip made the IME window oscillate between two geometries
  # (toolbar y 1373<->1495, probes alternating every ~2s), so
  # toolbar taps landed on the web page and blur hid the keyboard.
  # A top input never moves when the keyboard rises.
  cat >"$TMPD/panels.html" <<'EOF'
<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1,interactive-widget=resizes-visual">
<title>visual-panels</title>
<body style="margin:0;height:100vh;background:#ffffff;color:#111;font-family:sans-serif">
<div style="padding:28px;font-size:26px">visual background: panels</div>
<input id="inp" placeholder="tap to type" autocomplete="off" autocapitalize="off" style="position:fixed;left:12px;right:12px;top:110px;height:52px;font-size:20px;padding:0 12px">
</body>
EOF
  # Run55 root cause: `(cd && python & echo $!)` recorded the
  # subshell pid, cleanup killed the shell not python; the stale
  # server kept port 18765 serving a deleted TMPD -> panels got
  # 404, no input, no keyboard, grid taps landed on a white page.
  # exec makes $! the python pid; per-part port + curl proof.
  (cd "$TMPD" && exec python3 -m http.server $BG_PORT --bind 127.0.0.1 >/dev/null 2>&1) &
  HTTP_PID=$!
  adb reverse tcp:$BG_PORT tcp:$BG_PORT >/dev/null 2>&1
  _bg_ok=0
  for _i in 1 2 3 4 5; do
    if curl -sf "http://127.0.0.1:$BG_PORT/white.html" 2>/dev/null | grep -q "visual background"; then _bg_ok=1; break; fi
    sleep 1
  done
  log "background pages served on runner 127.0.0.1:$BG_PORT via adb reverse (http pid ${HTTP_PID:-none} curl_ok=$_bg_ok)"

  open_bg() { # $1 = white|color|dark
    local url="http://127.0.0.1:$BG_PORT/$1.html" i t
    # Force-launch the target app every segment and verify
    # fg (run53: segments ran on the launcher after a back
    # leak because nothing re-launched Chrome).
    for i in 1 2; do
      adb shell am start -a android.intent.action.VIEW -d "$url" \
        -n com.android.chrome/com.google.android.apps.chrome.Main >/dev/null 2>&1 || \
      adb shell am start -a android.intent.action.VIEW -d "$url" >/dev/null 2>&1
      wait_fg "$CHROME_PKG" "open_bg_$1" && break
      log "open_bg $1: Chrome not foreground, relaunching"
    done
    for i in 1 2 3; do
      sleep 2
      dump_ui "visual_bg_$1_try$i"
      if anr_present "$EV/visual_bg_$1_try$i.xml"; then
        clear_anr "$EV/visual_bg_$1_try$i.xml" "visual_bg_$1_try$i" || true; continue
      fi
      for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
        if find_tap "$EV/visual_bg_$1_try$i.xml" "$t"; then
          log "chrome FRE tapped '$t' (bg $1 pass $i)"; sleep 2; break
        fi
      done
      if $UI find-text "$EV/visual_bg_$1_try$i.xml" "Error response|Error code: 404" >/dev/null 2>&1; then
        log "background page $1 is 404 (stale bg server) - fast fail, no focus retries"; return 2
      fi
      if $UI find-text "$EV/visual_bg_$1_try$i.xml" "visual background|tap to type" >/dev/null 2>&1; then
        log "background page $1 visible on pass $i (fg=$(fg_package))"; return 0
      fi
    done
    log "background page $1 NOT confirmed visible (fg=$(fg_package)) - shot will show the truth"
    return 1
  }

  # Focus the page input and VERIFY the keyboard rose before
  # any shot counts (run #48: tap missed the bottom input,
  # shots had no keyboard). The input node is located from
  # the dump each try (its bounds move above the keyboard
  # once risen); geometry fallback is the measured bottom
  # input centre. Never tap blindly while the keyboard is
  # already up - that would hit keys.
  ensure_keyboard() { # $1 = label; 0 when keyboard verified
    # Run #52: verify twice, 2s apart - kb_color probed blue=0.727
    # mid-animation and the shot 1s later had no keyboard.
    local i xy pos1
    for i in 1 2 3 4; do
      snap "visual_kbprobe_$1"
      if kb_visible "visual_kbprobe_$1"; then
        pos1="$KB_POS"
        sleep 2
        snap "visual_kbprobe_$1"
        if kb_visible "visual_kbprobe_$1" && { [ "$KB_POS" = "$pos1" ] || [ "$VISUAL_PART" = "panels" ]; }; then
          log "keyboard verified visible stable ($1, try $i, pos=$KB_POS)"; return 0
        fi
        log "keyboard probe unstable ($1, try $i, pos ${pos1}->${KB_POS}) - settling, no blind input tap"
        sleep 2
        continue
      fi
      # Run #67: a panel surface over the white host page is
      # not a hidden keyboard - bottom-input taps land inside
      # the panel and never close it. Back closes the panel
      # (spike68); only in the panels part, never on the
      # colour/dark background pages where the frame band is
      # the page itself.
      if [ "$VISUAL_PART" = "panels" ] && [ "$(fg_package)" = "$CHROME_PKG" ] && \
         panel_surface_up "visual_kbprobe_$1"; then
        log "ensure_keyboard $1 try $i: panel surface up - guarded back to close panel, no input tap"
        back_guarded "$CHROME_PKG" "ensure_kb_panel_$1" || true
        sleep 2
        continue
      fi
      dump_ui "visual_focus_$1_$i"
      # Run #64 host change: panels back on Chrome white page
      # (bottom input). Run56 viewport oscillation (126px,
      # toolbar y two states) is now absorbed by lib
      # tap_toolbar_pm two-state recurrence + post-tap proof
      # (run63 grid TOOLBAR_TAP_VERIFIED); the overlay host
      # top-anchored keyboard rendered panels near-blank
      # (run63, product spike72 item), so it is out as host.
      xy=$($UI find-text "$EV/visual_focus_$1_$i.xml" "tap to type" 2>/dev/null || true)
      if is_xy "$xy"; then
        # shellcheck disable=SC2086
        tap_xy $xy; log "input tap at $xy (dump node, $1 try $i, fg=$(fg_package))"
      else
        tap_xy "$CX" $((SH - 185))
        log "input tap at $CX,$((SH - 185)) (bottom-input geometry, $1 try $i)"
      fi
      sleep 4
    done
    snap "visual_kbprobe_$1"
    if kb_visible "visual_kbprobe_$1"; then
      pos1="$KB_POS"
      sleep 2; snap "visual_kbprobe_$1"
      if kb_visible "visual_kbprobe_$1" && { [ "$KB_POS" = "$pos1" ] || [ "$VISUAL_PART" = "panels" ]; }; then
        log "keyboard verified visible stable ($1, after retries, pos=$KB_POS)"; return 0
      fi
    fi
    log "keyboard NOT visible stable after focus tries ($1) - frame/probe above say why"
    return 1
  }

  if [ "$DO_KB" = "1" ]; then
  for bg in white color dark; do
    deadline_ok "kb_$bg" || return 0
    reset_ime_state "before_bg_$bg" "$CHROME_PKG"
    open_bg "$bg" || true
    if ensure_keyboard "kb_$bg"; then
      log "VISUAL_KB_OK visual_kb_$bg keyboard verified before shot"
    else
      nav_fail "visual_kb_$bg" "no-keyboard-after-focus-retries"
    fi
    sleep 1
    shot "visual_kb_$bg"
    # spike128: numeric face evidence on white + colour hosts
    # (123 key bottom row x=165 y=772 per-mille; ABC back at
    # x=80 y=772, six-col four-row layout). Region adjudication:
    # plate tint, centred digit block, left punct column,
    # operator column div/mul/minus/plus glyphs, backspace op
    # colour top-right, blue return bottom-right, 0 wide centred
    # under 2/5/8, dot left of 0, comma left column, no occlusion.
    if [ "$bg" = "white" ] || [ "$bg" = "color" ]; then
      tap_pm 165 772 "123 numeric face ($bg)"
      sleep 2
      shot "visual_number_$bg"
      tap_pm 80 772 "ABC back to letters ($bg)"
      sleep 1
    fi
  done
  fi

  if [ "$DO_PANELS" != "1" ]; then
    reset_ime_state after_visual "$CHROME_PKG"
    return 0
  fi
  # ----- 3. Panels, from the white page -----
  # Each panel: pre-shot sha, tap, marker check, one retry
  # after close+refocus with jittered coordinates. A shot
  # byte-identical to the pre-shot or to an earlier required
  # shot is a missed tap (run #48 translate/voice = emoji),
  # logged immediately and counted bad, not discovered only
  # in validation.
  deadline_ok panels || return 0
  # Run #64 host change: panels back on Chrome white page.
  # Overlay host (run57-63) top-anchored the keyboard and
  # panels rendered near-blank (run63); Chrome bottom-input
  # oscillation is absorbed by two-state toolbar taps.
  ensure_panels_host() { # 0 when Chrome white page + keyboard up
    local htry
    for htry in 1 2; do
      if cancel_consent "panels_host$htry"; then
        log "panels host try $htry: consent dialog was up - cancelled"
      fi
      snap "visual_host_kbcheck$htry"
      if [ "$(fg_package)" = "$CHROME_PKG" ] && kb_visible "visual_host_kbcheck$htry"; then
        log "panels host: Chrome foreground, keyboard visible (try $htry, pos=$KB_POS)"
        return 0
      fi
      open_bg white || log "panels host try $htry: white page not confirmed visible"
      if [ "$(fg_package)" != "$CHROME_PKG" ]; then
        log "panels host try $htry: fg=$(fg_package) not Chrome after open_bg"
        continue
      fi
      ensure_keyboard "host_$htry" && return 0
      log "panels host: keyboard not up over Chrome white page (try $htry)"
    done
    return 1
  }
  consent_pregrant before_panels
  reset_ime_process before_panels
  reset_ime_state before_panels "$CHROME_PKG"
  if ! ensure_panels_host; then
    nav_fail visual_panel_grid "no-keyboard-before-panels-chrome-host"
    log "panels aborted fast: Chrome host keyboard not up (run64 host change)"
    reset_ime_state after_visual "$CHROME_PKG"; return 0
  fi
  log "panels host ready: Chrome white page + keyboard up (fg=$(fg_package))"

  close_panel() { # $1 = label
    # Run #53: header-back taps + blind backs while the panel
    # was not open walked Chrome out to the launcher search
    # page, and grid_visible accepted that page. Now: fg
    # must be Chrome, keyboard-up means already closed (no
    # back at all), otherwise at most two guarded actions,
    # header tap only when the grid marker proves the grid.
    if [ "$(fg_package)" != "$CHROME_PKG" ]; then
      log "panel close ($1): fg=$(fg_package) not Chrome host - restoring Chrome host, no back"
      ensure_panels_host
      return $?
    fi
    snap "visual_close_$1"
    if kb_visible "visual_close_$1"; then
      log "panel already closed ($1), keyboard visible, no back"; return 0
    fi
    # Run #67: panel surface up (hw not-downloaded state) -
    # the old "no grid + host text in dump" branch refocus-
    # tapped INTO the panel and the keyboard never returned.
    # Back closes the panel (spike68 unified return); the
    # surface probe proves a panel/grid is up so the back
    # cannot leak out of the bare host page (run53).
    if panel_surface_up "visual_close_$1"; then
      log "panel close ($1): panel surface up - guarded back closes panel"
      back_guarded "$CHROME_PKG" "close_panel_$1" || true
      sleep 2
      snap "visual_close_$1"
      if kb_visible "visual_close_$1"; then
        log "panel closed via back ($1), keyboard back"; return 0
      fi
      if [ "$(fg_package)" != "$CHROME_PKG" ]; then
        log "panel close ($1): fg left Chrome after back - restoring host"
        ensure_panels_host
        return $?
      fi
      log "panel close ($1): back sent, keyboard not back yet - falling through to header/refocus"
    elif ! grid_visible "visual_close_$1"; then
      dump_ui "visual_close_host_$1"
      if $UI find-text "$EV/visual_close_host_$1.xml" "visual background|tap to type" >/dev/null 2>&1; then
        log "panel close ($1): no panel surface, Chrome host present, keyboard down - refocusing page input, NO back"
        ensure_keyboard "close_$1"
        return $?
      fi
    fi
    local step
    for step in back header; do
      if [ "$step" = "back" ]; then
        back_guarded "$CHROME_PKG" "close_$1" || break
      else
        snap "visual_close_$1"
        if grid_visible "visual_close_$1"; then
          tap_pm 65 62 "panel header back ($1, grid proven)"; sleep 2
        else
          log "panel close ($1): grid not proven, header tap SKIPPED"
          break
        fi
      fi
      snap "visual_close_$1"
      if kb_visible "visual_close_$1"; then
        log "panel closed via $step ($1), keyboard back"; return 0
      fi
      if [ "$(fg_package)" != "$CHROME_PKG" ]; then
        log "panel close ($1): fg left Chrome host after $step - restoring Chrome host, no more backs"
        ensure_panels_host
        return $?
      fi
    done
    log "panel close unconfirmed ($1) - refocusing input"
    ensure_keyboard "close_$1"
  }

  open_grid() { # grid open without re-shooting the required shot
    local try
    for try in 1 2; do
      if [ "$(fg_package)" != "$CHROME_PKG" ]; then
        log "open_grid try $try: fg=$(fg_package) not Chrome host - restoring Chrome host"
        ensure_panels_host || true
      fi
      snap visual_grid_open_probe
      if [ "$(fg_package)" = "$CHROME_PKG" ] && grid_visible visual_grid_open_probe; then
        log "grid already open (try $try, fg=Chrome)"; return 0
      fi
      ensure_keyboard "grid_open_$try" || true
      tap_grid "$try"
      sleep 3
      snap visual_grid_open_probe
      if [ "$(fg_package)" = "$CHROME_PKG" ] && grid_visible visual_grid_open_probe; then
        log "grid opened (try $try)"; return 0
      fi
      log "grid open marker missing (try $try, fg=$(fg_package))"
      # Run #54: close_panel after every miss burned minutes
      # in probes/backs and leaked state. If the keyboard is
      # still up, the tap simply missed the toolbar row
      # (tall/candidate-strip geometry shifts it ~84px) -
      # next try uses another toolbar y, no close needed.
      snap visual_grid_open_probe
      if kb_visible visual_grid_open_probe; then
        log "grid_open try $try: keyboard still up - retrying toolbar y variant, no close"
      else
        close_panel "grid_open_$try" || true
      fi
    done
    return 1
  }

  # spike99: translate opens the 40dp strip above the candidate
  # bar (keyboard stays visible), not the old split panel. The
  # generic marker (keyboard must vanish) can never pass, and
  # tap_toolbar_pm retries on "no panel transition" - toggling
  # the strip back off (run96 visual_panel_translate). Strip
  # proof = TB_SLOT visible=true diag delta + keyboard visible
  # + shot differs from pre-shot (checked below).
  TB_STATUS_FILE="/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"
  tb_slot_count() {
    local n
    n=$(adb shell cat "$TB_STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -cF "TB_SLOT visible=true" || true)
    case "$n" in ''|*[!0-9]*) n=0 ;; esac
    echo "$n"
  }
  STRIP_SLOT_BEFORE=0
  tb_slot_last_visible() {
    adb shell cat "$TB_STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "TB_SLOT" | tail -1 | grep -qF "visible=true"
  }

  SEEN_SHAS=""
  panel_shot() { # $1=shot $2=marker(grid|hw|generic) $3..=tap cmd...
    local name="$1" marker="$2"; shift 2
    local try pre_sha sha marker_ok
    for try in 1 2; do
      deadline_ok "$name" || return 1
      # Segment isolation: force target app + surface before
      # every panel tap (run53 panels ran on the launcher).
      if [ "$(fg_package)" != "$CHROME_PKG" ]; then
        log "panel $name try $try: fg=$(fg_package) not Chrome host - restoring Chrome host"
        ensure_panels_host || true
      fi
      case "$name" in
        visual_panel_handwriting|visual_panel_ocr)
          open_grid || log "panel $name try $try: grid not proven before cell tap" ;;
        *)
          ensure_keyboard "pre_$name" || log "panel $name try $try: keyboard not proven before toolbar tap" ;;
      esac
      snap "visual_pre_$name"
      pre_sha=$(shot_sha_of "visual_pre_$name")
      [ "$marker" = "strip" ] && STRIP_SLOT_BEFORE=$(tb_slot_count)
      if [ "$name" = "visual_panel_grid" ] && [ "$try" = "1" ]; then
        log "DIAG_SEQ grid pre-tap fg=$(fg_package) frame=[$(ime_frame_v)] shot=visual_pre_$name.png"
      fi
      "$@" "$try"
      if [ "$name" = "visual_panel_grid" ] && [ "$try" = "1" ]; then
        sleep 1; snap visual_diag_grid_1s
        log "DIAG_SEQ grid +1s fg=$(fg_package) frame=[$(ime_frame_v)] shot=visual_diag_grid_1s.png"
        kb_visible visual_diag_grid_1s || log "DIAG_SEQ grid +1s keyboard surface NOT visible"
        grid_visible visual_diag_grid_1s || log "DIAG_SEQ grid +1s grid marker NOT visible"
        sleep 2; snap visual_diag_grid_3s
        log "DIAG_SEQ grid +3s fg=$(fg_package) frame=[$(ime_frame_v)] shot=visual_diag_grid_3s.png"
        adb logcat -d 2>/dev/null | grep -iE "onWindowShown|onWindowHidden|onStartInput|onFinishInput" | tail -5 | \
          while IFS= read -r ln; do log "DIAG_SEQ logcat: $ln"; done
      else
        sleep 3
      fi
      shot "$name"
      sha=$(shot_sha_of "$name")
      marker_ok=0
      case "$marker" in
        strip)
          if [ "$(tb_slot_count)" -gt "$STRIP_SLOT_BEFORE" ] && tb_slot_last_visible && kb_visible "$name"; then
            marker_ok=1
            log "panel marker $name: strip proven (TB_SLOT visible=true delta, keyboard visible)"
          else
            log "panel marker $name: strip not proven (TB_SLOT delta=$(( $(tb_slot_count) - STRIP_SLOT_BEFORE )), keyboard visible check next)"
          fi ;;
        grid) grid_visible "$name" && marker_ok=1 ;;
        hw) hw_panel_visible "$name" && marker_ok=1 ;;
        generic|jev)
          # No calibrated band for this panel: it must at
          # least replace the keyboard surface and differ
          # from the pre-shot. JEV additionally must not be
          # the system screen-capture consent dialog (run50:
          # generic marker let the consent box through).
          local _gl _gmn _gsd
          _gl=$(probe_bands_frame "$name" 500 481 944 637)
          _gmn=$(band_field "$_gl" mean); _gsd=$(band_field "$_gl" stdev)
          if [ -n "$_gmn" ] && [ "$_gmn" -ge 252 ] && [ -n "$_gsd" ] && [ "$_gsd" -le 2 ]; then
            log "panel marker $name: plain white page (mean=$_gmn stdev=$_gsd) - keyboard hidden, panel did not open (run56 OCR false-OK)"
          elif kb_visible "$name"; then
            log "panel marker $name: keyboard still visible - panel did not open"
          elif [ "$marker" = "jev" ] && dump_has "visual_jev_consent_check" "Start recording or casting|Start now"; then
            log "panel marker $name: consent dialog still up - not the JEV panel"
          else
            marker_ok=1
          fi ;;
      esac
      # Run #64: panels live over the Chrome white page.
      # Any other fg (launcher/settings/consent) invalidates.
      if [ "$(fg_package)" != "$CHROME_PKG" ]; then
        log "panel marker $name: fg=$(fg_package) not Chrome host $CHROME_PKG - not a panel over the Chrome host"
        marker_ok=0
      fi
      # Consent/Schemata dump checks only where they can
      # occur (JEV capture); dumping every panel burned the
      # run53 job budget on idle-state failures.
      if [ "$name" = "visual_panel_jev" ] && consent_up "visual_panel_consent_$name"; then
        log "panel marker $name: consent dialog up - cancelling, shot invalid"
        cancel_consent "panel_$name" || true
        marker_ok=0
      fi
      if [ -n "$sha" ] && [ "$sha" = "$pre_sha" ]; then
        log "panel marker $name: shot identical to pre-shot (missed tap, try $try)"
        marker_ok=0
      fi
      case " $SEEN_SHAS " in
        *" $sha "*)
          log "panel marker $name: duplicate-sha vs earlier required shot (try $try)"
          marker_ok=0 ;;
      esac
      if [ "$marker_ok" = "1" ]; then
        log "VISUAL_PANEL_OK $name marker=$marker try=$try sha256=$sha"
        SEEN_SHAS="$SEEN_SHAS $sha"
        return 0
      fi
      log "panel $name marker missing on try $try (marker=$marker sha=$sha pre=$pre_sha)"
      if [ "$try" = "1" ]; then
        snap "visual_retry_$name"
        if kb_visible "visual_retry_$name"; then
          log "panel $name retry: keyboard still up - no close, next toolbar/cell variant"
        else
          close_panel "$name" || true
        fi
      fi
    done
    nav_fail "$name" "panel-marker-missing-after-retry"
    SEEN_SHAS="$SEEN_SHAS $(shot_sha_of "$name")"
    return 1
  }

  tap_grid() { tap_toolbar_pm "$SW" "$SH" 83 "toolbar grid try$1" visual_toolbar_probe; }
  tap_hw_cell() { # card centre measured run #48 hw_grid.png:
    # card x42..276 y1685..1885, centre (159,1785) =
    # per-mille (147,362) of frame (0,1436,1080,2400).
    if [ "$1" = "1" ]; then tap_pm 147 362 "grid handwriting card centre"; else tap_pm 139 313 "grid handwriting cell retry"; fi
  }
  tap_ocr_cell() { # OCR card centre (412,1785) = (381,362)
    if [ "$1" = "1" ]; then tap_pm 381 362 "grid OCR card centre"; else tap_pm 375 313 "grid OCR cell retry"; fi
  }
  tap_emoji() { tap_toolbar_pm "$SW" "$SH" 250 "toolbar emoji try$1" visual_toolbar_probe; }
  tap_translate() {
    # spike99: ONE tap only. tap_toolbar_pm verifies a panel
    # transition (blue key gone / shifted >200px) and retries -
    # the strip shifts the keyboard by only 40dp, so its retry
    # toggled the strip back off (run96). Proof is the strip
    # marker (TB_SLOT delta) in panel_shot, not a transition.
    snap visual_toolbar_probe
    if kb_visible visual_toolbar_probe; then
      local y=$((KB_LOC_TOP - 595 * SH / 2400))
      log "toolbar translate single tap try$1 x=$((SW * 417 / 1000)) y=$y"
      tap_xy $((SW * 417 / 1000)) "$y"
    else
      log "toolbar translate try$1: keyboard not located, no blind tap"
    fi
  }
  close_strip_translate() {
    # Strip keeps the keyboard up, so close_panel sees a visible
    # keyboard and does nothing; toggle the strip off explicitly
    # or it contaminates the voice/JEV panel shots.
    snap visual_close_translate_strip
    if kb_visible visual_close_translate_strip; then
      local y=$((KB_LOC_TOP - 595 * SH / 2400))
      log "closing translate strip: single tap x=$((SW * 417 / 1000)) y=$y"
      tap_xy $((SW * 417 / 1000)) "$y"
      sleep 2
    fi
  }
  tap_voice() { tap_toolbar_pm "$SW" "$SH" 583 "toolbar voice try$1" visual_toolbar_probe; }
  tap_jev() {
    tap_toolbar_pm "$SW" "$SH" 750 "toolbar AI (JEV) try$1" visual_toolbar_probe
    # run50: one consent tap was logged approved yet the shot
    # still showed the dialog. Loop until the dialog is gone
    # from the dump, with a geometry fallback tap on the
    # Start-now button (measured run50: x~790 y~665 per-mille
    # of screen), then wait for the panel to render.
    local i
    for i in $(seq 1 16); do
      sleep 1
      DUMP_ATTEMPTS=1 dump_ui "visual_jev_try$i"
      # Run #52: empty dump (UI not idle) is not "dialog gone".
      if [ -s "$EV/visual_jev_try$i.xml" ] && \
         ! $UI find-text "$EV/visual_jev_try$i.xml" "Start recording or casting|Start now" >/dev/null 2>&1; then
        log "JEV consent dialog gone on pass $i"; break
      fi
      if [ -s "$EV/visual_jev_try$i.xml" ] && \
         find_tap "$EV/visual_jev_try$i.xml" "^(Start now|立即开始|开始)$"; then
        log "JEV screen-capture consent tapped on pass $i"
      else
        tap_xy $((SW * 790 / 1000)) $((SH * 665 / 1000))
        log "JEV consent geometry fallback tap on pass $i (dump_empty=$([ -s "$EV/visual_jev_try$i.xml" ] && echo 0 || echo 1))"
      fi
    done
    sleep 8
  }

  panel_shot visual_panel_grid grid tap_grid || true
  # panel_shot itself open_grid()s before each cell tap;
  # the old caller-side pre-open duplicated the whole
  # open/close cycle (run #54 time sink).
  panel_shot visual_panel_handwriting hw tap_hw_cell || true
  close_panel handwriting || true
  panel_shot visual_panel_ocr generic tap_ocr_cell || true
  close_panel ocr || true

  panel_shot visual_panel_emoji generic tap_emoji || true
  close_panel emoji || true
  panel_shot visual_panel_translate strip tap_translate || true
  close_strip_translate || true
  close_panel translate || true
  panel_shot visual_panel_voice generic tap_voice || true
  close_panel voice || true
  panel_shot visual_panel_jev jev tap_jev || true
  close_panel jev || true
  # State isolation for the next check (run #52): panel closed,
  # consent cleared, keyboard hidden, IME re-selected.
  reset_ime_state after_visual "$CHROME_PKG"
  _ime_id=$(adb shell ime list -a 2>/dev/null | extract_ime_id)
  if [ -n "$_ime_id" ]; then
    adb shell ime enable "$_ime_id" >/dev/null 2>&1
    adb shell ime set "$_ime_id" >/dev/null 2>&1
    log "ime re-selected after visual: $_ime_id"
  fi
  adb shell input keyevent KEYCODE_HOME >/dev/null 2>&1; sleep 2
  log "visual state isolation done: fg=$(fg_package) frame=[$(ime_frame_v)]"
}


if [ "${VISUAL_VALIDATE_ONLY:-0}" = "1" ]; then
  log "VISUAL_VALIDATE_ONLY=1: navigation skipped, validating existing evidence only"
else
  nav_all
fi

# ---------- validation: completeness is the gate ----------
log "--- visual gate validation (required shots, min ${MIN_BYTES}B, PNG, mutually distinct) ---"
OK_LIST=""; BAD_LIST=""; SHA_LIST=""
# Split checks run sequentially into one evidence dir: seed
# duplicate detection with shots from earlier parts so a
# re-photographed screen cannot pass in a later part.
for name in $ALL_REQUIRED; do
  case " $REQUIRED " in *" $name "*) continue ;; esac
  [ -f "$EV/$name.png" ] && SHA_LIST="$SHA_LIST $(sha256sum "$EV/$name.png" 2>/dev/null | cut -d' ' -f1)"
done
for name in $REQUIRED; do
  f="$EV/$name.png"
  if [ ! -f "$f" ]; then
    log "VISUAL_MISSING $name.png"; BAD_LIST="$BAD_LIST $name(missing)"; continue
  fi
  bytes=$(wc -c <"$f")
  magic=$(head -c 4 "$f" 2>/dev/null | od -An -tx1 | tr -d ' \n')
  sha=$(sha256sum "$f" 2>/dev/null | cut -d' ' -f1)
  log "VISUAL_SHOT $name.png bytes=$bytes sha256=$sha png_magic=$magic"
  if [ "$bytes" -lt "$MIN_BYTES" ] || [ "$magic" != "89504e47" ]; then
    BAD_LIST="$BAD_LIST $name(invalid:${bytes}B,magic=$magic)"; continue
  fi
  case " $SHA_LIST " in
    *" $sha "*) BAD_LIST="$BAD_LIST $name(duplicate-sha)"; continue ;;
  esac
  case " ${NAV_FAIL:-} " in
    *" $name:"*) BAD_LIST="$BAD_LIST $name(nav-marker-missing)"; SHA_LIST="$SHA_LIST $sha"; continue ;;
  esac
  SHA_LIST="$SHA_LIST $sha"
  OK_LIST="$OK_LIST $name"
done
OK_N=$(printf '%s' "$OK_LIST" | wc -w)
REQ_N=$(printf '%s' "$REQUIRED" | wc -w)
log "VISUAL_NAV_FAIL_LIST:${NAV_FAIL:- none}"
log "VISUAL_SHOTS ok=$OK_N/$REQ_N bad:${BAD_LIST:- none}"

# spike104: auto-contrast corrections (if any) for adjudication;
# kb_white/color/dark shots must show readable key/candidate text.
adb shell cat "/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt" 2>/dev/null | tr -d '\r' | grep -E "AUTO_CONTRAST|PY_STRIP" | tail -10 | while IFS= read -r ln; do log "DIAG $ln"; done
log "--- region-by-region review placeholders (adjudicator fills every line, compares v4 card + design tokens, attaches shots to the report) ---"
for name in $REQUIRED; do
  log "VISUAL_REVIEW [ ] $name.png 底板tint=_ 键影=_ 棱线=_ 功能键=_ 顶栏=_ 分组=_ 图标=_ 浮层遮挡=_ 模糊带=_ 文字可读(深/浅/彩背景自动对比)=_ 对照v4/token结论=_"
done

VERDICT_DONE=1
if [ "$OK_N" = "$REQ_N" ]; then
  log "VERDICT $CHECK_NAME: PASS (shots complete $OK_N/$REQ_N and distinct; layering NOT judged here - delivery still requires the filled VISUAL_REVIEW lines and the shots attached to the report)"
else
  log "VERDICT $CHECK_NAME: FAIL (shots ok=$OK_N/$REQ_N bad:${BAD_LIST:- none}; no shots, no delivery - fix bench geometry or product navigation and rerun, do not ship blind)"
fi
