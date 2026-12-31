#!/usr/bin/env bash
# Check: bench-debt screenshot segments (spike138/139 owed items,
# prepared 2026-12-23; see bench-debt-screenshots-prep-2026-12-23.md).
# One check, five owed items:
#   1. Open-source license page, full list scrolled to the bottom
#      (About -> Open source licenses; explicit attribution rows +
#      AboutLibraries rows counted from the dump union).
#   2. Renamed color schemes in the picker (Keyboard style ->
#      Color scheme): the four spike138 names must be VISIBLE in
#      a shot (dialog ScrollView composes off-screen cards, so
#      dump presence alone does not count), then apply one and
#      restore the default, reading the check mark back.
#   3. Old-id migration (botanical/olivia/mizu/dracula aliases):
#      NOT provable on this bench - seeding the old pref needs
#      run-as into private shared_prefs, which this bench does
#      not have (check_glide/check_macro headers). This script
#      only probes run-as and logs it; migration stays 0 and the
#      verdict text says so. Item 2's apply/restore is the
#      degraded canonical-id evidence, not migration proof.
#   4. In-app privacy page opens (About -> Privacy policy).
#   5. Plugin consent + management license rows and the View
#      license disclosure (spike139): a bench-generated example
#      package (MIT, LICENSE file) is pushed to Download and
#      imported through the real SAF picker; consent shot,
#      consent disclosure shot, install, management shot,
#      management disclosure shot, then delete cleanup.
# Sentinel counts ONLY from the diagnostics page pinned section
# (check_backspace shape), never from logcat.
# ASCII-only script: Chinese UI strings are matched with \u
# escapes in the regexes (python re), so a web-UI push cannot
# mangle them (check_theme precedent).
# PASS here means the screenshot segments landed with textual
# markers; the adjudicator must still eyeball every debt_*.png.
# Migration is explicitly NOT covered by a PASS.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK debt (spike138/139 bench-debt screenshots) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.153 (20270242)}"
EXPECT_SENTINEL="logging enabled version=$EXPECT_VERSION"
log "expected sentinel: $EXPECT_SENTINEL"
[ "${BENCH_SETUP_FAIL:-0}" = "1" ] && log "note: BENCH_SETUP_FAIL=1 - running anyway for evidence"
[ "${BENCH_WIZARD_FAIL:-0}" = "1" ] && log "note: BENCH_WIZARD_FAIL=1 - running anyway for evidence"

VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT debt: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400 ;; esac
CX=$((SW / 2))
STATUS_FILE="/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"
log "screen ${SW}x${SH}"

# --- embedded visible-node helper (ASCII only) ---
# uiautomator dumps of a ScrollView include off-screen children
# (color-picker cards, consent/management columns), so taps and
# "visible in shot" checks must require the node centre to be
# inside the physical screen (check_theme helper shape).
HELPER="$(mktemp /tmp/debt_ui.XXXXXX.py)"
cat >"$HELPER" <<'PYEOF'
import re, sys
import xml.etree.ElementTree as ET

def load(p):
    return ET.parse(p).getroot()

def bounds(n):
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds") or "")
    return tuple(map(int, m.groups())) if m else None

def label(n):
    return ((n.get("text") or "") + " " + (n.get("content-desc") or "")).strip()

def parents(root):
    return {c: p for p in root.iter() for c in p}

def visible_centre(b, W, H):
    if not b:
        return None
    cx, cy = (b[0] + b[2]) // 2, (b[1] + b[3]) // 2
    if 0 <= cx < W and 0 <= cy < H:
        return (cx, cy)
    return None

cmd = sys.argv[1]
if cmd == "visible-tap":  # dump pattern W H -> "x y", visible only
    root = load(sys.argv[2]); par = parents(root)
    rx = re.compile(sys.argv[3], re.IGNORECASE)
    W, H = int(sys.argv[4]), int(sys.argv[5])
    for field in ("text", "content-desc"):
        for n in root.iter("node"):
            if not rx.search(n.get(field) or ""):
                continue
            # Prefer the matched node's own centre when it is
            # visible and row-sized (DocumentsUI lesson, run #16);
            # else the nearest clickable ancestor, also visible.
            b = bounds(n)
            xy = visible_centre(b, W, H)
            if xy and b and (b[3] - b[1]) <= 300 and (b[2] - b[0]) >= 40:
                print(xy[0], xy[1]); sys.exit(0)
            cur, depth = n, 0
            while cur is not None and depth <= 6:
                if cur.get("clickable") == "true":
                    cb = bounds(cur)
                    xy = visible_centre(cb, W, H)
                    if xy and cb and (cb[3] - cb[1]) <= 800:
                        print(xy[0], xy[1]); sys.exit(0)
                    break
                cur = par.get(cur); depth += 1
    sys.exit(1)
elif cmd == "visible-has":  # dump pattern W H -> 0 if a visible node matches
    root = load(sys.argv[2])
    rx = re.compile(sys.argv[3], re.IGNORECASE)
    W, H = int(sys.argv[4]), int(sys.argv[5])
    for n in root.iter("node"):
        if rx.search(label(n)) and visible_centre(bounds(n), W, H):
            sys.exit(0)
    sys.exit(1)
elif cmd == "distinct-count":  # textfile pattern -> distinct matching lines
    rx = re.compile(sys.argv[3], re.IGNORECASE)
    seen = set()
    with open(sys.argv[2], encoding="utf-8", errors="ignore") as fh:
        for line in fh:
            line = line.strip()
            if line and rx.search(line):
                seen.add(line)
    print(len(seen))
else:
    sys.exit(2)
PYEOF

shot() { # $1 = basename (debt_*)
  snap "$1"
  local bytes=0 sha="none"
  [ -f "$EV/$1.png" ] && bytes=$(wc -c <"$EV/$1.png")
  [ -f "$EV/$1.png" ] && sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "DEBT_SHOT $1.png bytes=$bytes sha256=$sha"
}

dump_has() { # $1 = dump basename, $2 = regex
  [ -s "$EV/$1.xml" ] && $UI find-text "$EV/$1.xml" "$2" >/dev/null 2>&1
}

visible_has() { # $1 = dump basename, $2 = regex
  [ -s "$EV/$1.xml" ] && python3 "$HELPER" visible-has "$EV/$1.xml" "$2" "$SW" "$SH" 2>/dev/null
}

visible_tap() { # $1 = dump basename, $2 = regex
  local xy
  xy=$(python3 "$HELPER" visible-tap "$EV/$1.xml" "$2" "$SW" "$SH" 2>/dev/null) || return 1
  [ -n "$xy" ] || return 1
  # shellcheck disable=SC2086
  tap_xy $xy
  return 0
}

# Back is only sent while our package is foreground (run #53:
# a blind back in settings exits to the launcher).
back_guarded() { # $1 = label
  local fg; fg=$(fg_package)
  if [ "$fg" != "$PKG" ]; then
    log "back SKIPPED ($1): fg=$fg != $PKG - no leak"
    return 1
  fi
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
  log "back sent ($1, fg was $PKG, now fg=$(fg_package))"
}

# Readiness gate leaves the test-input overlay + keyboard over
# settings; scroll swipes then land inside the overlay and the
# list never moves (check_japanese run51/55 shape). Back only
# when the overlay sheet hint is actually in the dump.
hide_overlay_reopen() { # $1 = label
  dump_ui "debt_hide_$1"
  if dump_has "debt_hide_$1" "Type text|\\u8f93\\u5165\\u6587\\u672c"; then
    log "debt hiding overlay/keyboard before row search ($1)"
    back_guarded "hide_$1" || true
    adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
    sleep 3
    dump_ui "debt_hide_${1}_after"
    if dump_has "debt_hide_${1}_after" "All apps"; then
      log "debt launcher after hide ($1) - relaunching settings"
      adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
      sleep 3
    fi
  fi
}

settings_root_ok() { # $1 = dump basename (check_visual strict root)
  dump_has "$1" "Appearance" && dump_has "$1" "Keyboard style|Schemata|Candidates window"
}

# Tap a settings-HOME row: clear-top relaunch, hide overlay,
# search toward the top first then downward (run #37 order
# independence), ANR cleared in-flow, launcher relaunched,
# known-subpage backs only in the first passes.
tap_home_row() { # $1 = anchored regex, $2 = label
  adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  hide_overlay_reopen "$2"
  local i marker backs=0 dir="up" top_passes=0 prev_hash="" hash="" stalls=0
  for i in $(seq 1 40); do
    dump_ui "debt_home_${2}_$i"
    if anr_present "$EV/debt_home_${2}_$i.xml"; then
      log "LAUNCHER_ANR (debt home row $2 pass $i)"
      save_anr_evidence "$EV/debt_home_${2}_$i.xml" "debt_home_${2}_$i"
      clear_anr "$EV/debt_home_${2}_$i.xml" "debt_home_${2}_$i" || true
      sleep 1; continue
    fi
    if dump_has "debt_home_${2}_$i" "All apps"; then
      log "debt home row ($2 pass $i): launcher seen - relaunching"
      adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
      sleep 3; continue
    fi
    # run68: clear-top relaunch does not pop the Keyboard style
    # fragment either; after the colors segment the About and
    # Script plugins searches scrolled that subpage to its
    # bottom and never reached the home list (its title also
    # reads "Keyboard style", so the home-like guard below
    # cleared any marker). Subpage-only rows identify it:
    # Glass texture + Full theme editor, with no home-only
    # APPEARANCE / Color scheme editor co-visible.
    if dump_has "debt_home_${2}_$i" "Glass texture" && \
       dump_has "debt_home_${2}_$i" "Full theme editor" && \
       ! dump_has "debt_home_${2}_$i" "APPEARANCE|Color scheme editor"; then
      case "$2" in
        kbstyle_*)
          log "debt home row ($2 pass $i): already on Keyboard style subpage"
          return 0 ;;
      esac
      if [ "$backs" -lt 4 ]; then
        backs=$((backs + 1))
        log "debt home row ($2 pass $i): Keyboard style subpage - Back to root ($backs/4)"
        back_guarded "home_${2}_kbstyle" || true
        continue
      fi
    fi
    if visible_tap "debt_home_${2}_$i" "$1"; then
      log "debt home row tapped ($2 pass $i dir=$dir)"; sleep 2; return 0
    fi
    # run67: clear-top relaunch does not pop the About fragment,
    # and the lib marker set has no About entry - back out of a
    # known About subpage explicitly (never when About is target).
    if [ "$2" != "about" ] && [ "$backs" -lt 4 ] && dump_has "debt_home_${2}_$i" "Check for app updates"; then
      backs=$((backs + 1))
      log "debt home row ($2 pass $i): About subpage - Back to root ($backs/4)"
      back_guarded "home_${2}_about" || true
      continue
    fi
    # run67: launcher dump has no "All apps" text on this image;
    # a dump with no app-package nodes means we left the app.
    if ! grep -q 'package="com.lingxi.inputmethod"' "$EV/debt_home_${2}_$i.xml" 2>/dev/null; then
      log "debt home row ($2 pass $i): outside app - relaunching"
      adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
      sleep 3; continue
    fi
    marker="$(settings_subpage_marker "$EV/debt_home_${2}_$i.xml")"
    # run67: home list itself carries a Clipboard row; the lib
    # marker false-positived on the home dump and Back exited
    # the app. Never marker-back from a home-like dump.
    if dump_has "debt_home_${2}_$i" "Rimes with your keystrokes|Appearance|Keyboard style|Schemata"; then
      marker=""
    fi
    if [ -n "$marker" ] && [ "$backs" -lt 4 ] && [ "$i" -le 2 ]; then
      backs=$((backs + 1))
      log "debt home row ($2 pass $i): subpage marker=$marker - Back to root ($backs/4)"
      back_guarded "home_${2}_subpage" || true
      continue
    fi
    hash="$(sha256sum "$EV/debt_home_${2}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; then stalls=$((stalls + 1)); else stalls=0; fi
    if [ "$dir" = "up" ] && { [ "$top_passes" -ge 12 ] || { [ "$top_passes" -ge 1 ] && [ "$stalls" -ge 3 ]; }; }; then
      dir="down"; prev_hash=""; stalls=0
      log "debt home row ($2): top reached after $top_passes toward-top pass(es) - searching downward"
    elif [ "$dir" = "down" ] && [ "$stalls" -ge 3 ]; then
      log "debt home row ($2): bottom reached (dump unchanged x3) - row absent"
      break
    fi
    prev_hash="$hash"
    if [ "$dir" = "up" ]; then
      top_passes=$((top_passes + 1)); scroll_settings_toward_top "$CX" "$SH"
    else
      scroll_settings_toward_bottom "$CX" "$SH"
    fi
  done
  log "debt home row NOT found ($2)"
  return 1
}

# Tap a row on the CURRENT page (subpage/dialog/manage column):
# no relaunch (that would leave the page), visible taps only,
# toward-top passes first in case the page is left scrolled.
tap_page_row() { # $1 = regex, $2 = label, $3 = max passes (default 24)
  local i dir="up" up_passes=0 prev_hash="" hash="" stalls=0 max="${3:-24}"
  for i in $(seq 1 "$max"); do
    dump_ui "debt_page_${2}_$i"
    if anr_present "$EV/debt_page_${2}_$i.xml"; then
      log "LAUNCHER_ANR (debt page row $2 pass $i)"
      save_anr_evidence "$EV/debt_page_${2}_$i.xml" "debt_page_${2}_$i"
      clear_anr "$EV/debt_page_${2}_$i.xml" "debt_page_${2}_$i" || true
      sleep 1; continue
    fi
    if visible_tap "debt_page_${2}_$i" "$1"; then
      log "debt page row tapped ($2 pass $i dir=$dir)"; sleep 2; return 0
    fi
    hash="$(sha256sum "$EV/debt_page_${2}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; then stalls=$((stalls + 1)); else stalls=0; fi
    if [ "$dir" = "up" ] && { [ "$up_passes" -ge 6 ] || { [ "$up_passes" -ge 1 ] && [ "$stalls" -ge 2 ]; }; }; then
      dir="down"; prev_hash=""; stalls=0
      log "debt page row ($2): top reached - searching downward"
    elif [ "$dir" = "down" ] && [ "$stalls" -ge 3 ]; then
      log "debt page row ($2): bottom reached (dump unchanged x3) - row absent"
      break
    fi
    prev_hash="$hash"
    if [ "$dir" = "up" ]; then
      up_passes=$((up_passes + 1)); scroll_settings_toward_top "$CX" "$SH"
    else
      scroll_settings_toward_bottom "$CX" "$SH"
    fi
  done
  log "debt page row NOT found ($2)"
  return 1
}

# Scroll-collect a list page: dump union text + one shot per
# distinct screen, until the dump stops changing (bottom) or
# the pass cap. Sets COLLECT_BOTTOM / COLLECT_PASSES.
COLLECT_BOTTOM=0; COLLECT_PASSES=0
collect_scroll() { # $1 = label, $2 = shot prefix, $3 = union file, $4 = max passes
  local label="$1" prefix="$2" union="$3" max="$4"
  local i hash prev_hash="" stalls=0 n=0
  : >"$union"
  COLLECT_BOTTOM=0; COLLECT_PASSES=0
  for i in $(seq 1 "$max"); do
    dump_ui "debt_collect_${label}_$i"
    $UI all-text "$EV/debt_collect_${label}_$i.xml" 2>/dev/null >>"$union" || true
    hash="$(sha256sum "$EV/debt_collect_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; then
      stalls=$((stalls + 1))
      log "debt collect ($label pass $i): dump unchanged stall=$stalls"
      if [ "$stalls" -ge 2 ]; then COLLECT_BOTTOM=1; break; fi
    else
      stalls=0; n=$((n + 1))
      shot "${prefix}_$n"
    fi
    prev_hash="$hash"
    COLLECT_PASSES=$i
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  log "debt collect ($label): passes=$COLLECT_PASSES shots=$n bottom=$COLLECT_BOTTOM union_lines=$(wc -l <"$union" 2>/dev/null || echo 0)"
}

# ---------- 0. Diagnostics sentinel (pinned section only) ----------
SENTINEL_OK=0; DIAG_OPEN=0
adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
sleep 3
hide_overlay_reopen diag
for i in $(seq 1 20); do
  dump_ui "debt_diag_try$i"
  if anr_present "$EV/debt_diag_try$i.xml"; then
    clear_anr "$EV/debt_diag_try$i.xml" "debt_diag_try$i" || true
    continue
  fi
  if visible_tap "debt_diag_try$i" "View JevLog \\(diagnostics\\)|JevLog"; then
    DIAG_OPEN=1; log "debt diagnostics row tapped on pass $i"; break
  fi
  scroll_settings_toward_bottom "$CX" "$SH"
done
log "DIAG_OPEN=$DIAG_OPEN"
: >"$EV/debt_diag_text.txt"
if [ "$DIAG_OPEN" = "1" ]; then
  for i in 1 2 3 4; do
    sleep 1
    dump_ui "debt_diag_$i"; shot "debt_diag_$i"
    $UI all-text "$EV/debt_diag_$i.xml" 2>/dev/null >>"$EV/debt_diag_text.txt" || true
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  log "--- debt diag pinned lines (verbatim) ---"
  grep -h "logging enabled" "$EV/debt_diag_text.txt" 2>/dev/null | sort -u | tee -a "$EV/results.txt" || true
  log "--- end debt diag pinned lines ---"
  grep -qF "$EXPECT_SENTINEL" "$EV/debt_diag_text.txt" 2>/dev/null && SENTINEL_OK=1
fi
log "SENTINEL_OK=$SENTINEL_OK (diag pinned section only)"

# ---------- 1. Color schemes: new names visible, apply, restore ----------
# spike138 renames (jevglass.trime.yaml preset names):
FOREST='\u690d\u7269\u56ed\u00b7\u68ee\u7eff'
CREAM='\u5976\u6cb9\u7c89\u9edb'
AQUA='\u6c34\u8272\u00b7\u6d45\u84dd'
NIGHT='\u591c\u5e55\u00b7\u7d2b\u7ea2'
DEFAULT_SCHEME='\u7075\u7280\u6db2\u6001\u73bb\u7483'
COLORS_NEW_OK=0; COLORS_APPLY_OK=0; COLORS_RESTORE_OK=0
COLORS_SEEN=""
open_color_picker() { # $1 = label; home -> Keyboard style -> Color scheme row
  tap_home_row "^Keyboard style$|^\\u952e\\u76d8\\u6837\\u5f0f$" "kbstyle_$1" || return 1
  # Anchored: the summary "Select a color scheme" and the home
  # "Color scheme editor" row must never match this row.
  tap_page_row "^Color scheme$|^\\u914d\\u8272$" "colorscheme_$1" 16 || return 1
  sleep 2
  dump_ui "debt_colors_open_$1"
  if dump_has "debt_colors_open_$1" "^Color scheme$|^\\u914d\\u8272$" && \
     dump_has "debt_colors_open_$1" "$DEFAULT_SCHEME"; then
    log "debt color picker open ($1)"
    return 0
  fi
  log "debt color picker NOT confirmed open ($1); visible texts:"
  $UI all-text "$EV/debt_colors_open_$1.xml" 2>/dev/null | head -20 | tee -a "$EV/results.txt" || true
  return 1
}
if open_color_picker main; then
  # Scroll the dialog, recording which new names are VISIBLE in
  # each shot (off-screen composed cards do not count).
  for i in $(seq 1 12); do
    dump_ui "debt_colors_$i"
    for pair in "forest:$FOREST" "cream:$CREAM" "aqua:$AQUA" "night:$NIGHT"; do
      nm="${pair%%:*}"; rx="${pair#*:}"
      if visible_has "debt_colors_$i" "$rx"; then
        case " $COLORS_SEEN " in *" $nm "*) ;; *) COLORS_SEEN="$COLORS_SEEN $nm" ;; esac
      fi
    done
    shot "debt_colors_$i"
    log "debt colors pass $i visible new names so far:$COLORS_SEEN"
    case "$COLORS_SEEN" in *forest*cream*aqua*night*) break ;; esac
    # Order in the grid is forest/cream then aqua/night, but do
    # not rely on seen-order: stop only when all four present.
    seen_n=$(printf '%s' "$COLORS_SEEN" | wc -w)
    [ "$seen_n" -ge 4 ] && break
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  seen_n=$(printf '%s' "$COLORS_SEEN" | wc -w)
  [ "$seen_n" -ge 4 ] && COLORS_NEW_OK=1
  log "COLORS_NEW_OK=$COLORS_NEW_OK seen:$COLORS_SEEN"
  # Degraded canonical-id evidence: apply forest, read the
  # check mark back in a reopened picker, restore default.
  if tap_page_row "$FOREST" colors_apply_forest 12; then
    sleep 2
    dump_ui debt_colors_applied
    shot debt_colors_applied
    if open_color_picker verify_forest; then
      dump_ui debt_colors_verify_forest
      shot debt_colors_verify_forest
      if dump_has debt_colors_verify_forest "${FOREST}.*\\u2713"; then
        COLORS_APPLY_OK=1
        log "debt forest scheme applied (check mark read back)"
      else
        log "debt forest check mark NOT read back; picker texts:"
        $UI all-text "$EV/debt_colors_verify_forest.xml" 2>/dev/null | head -30 | tee -a "$EV/results.txt" || true
      fi
      # Restore default from the same picker (scroll to top card).
      if tap_page_row "$DEFAULT_SCHEME" colors_restore_default 12; then
        sleep 2
        if open_color_picker verify_default; then
          dump_ui debt_colors_verify_default
          shot debt_colors_verify_default
          if dump_has debt_colors_verify_default "${DEFAULT_SCHEME}.*\\u2713"; then
            COLORS_RESTORE_OK=1
            log "debt default scheme restored (check mark read back)"
          fi
          # Close the picker with its Cancel button, not a blind back.
          dump_ui debt_colors_cancel
          if visible_tap debt_colors_cancel "^Cancel$|^\\u53d6\\u6d88$"; then
            log "debt color picker closed via Cancel"
            sleep 1
          else
            back_guarded colors_cancel || true
          fi
        fi
      fi
    fi
  fi
fi
log "COLORS flags new=$COLORS_NEW_OK apply=$COLORS_APPLY_OK restore=$COLORS_RESTORE_OK"
# Cascade guard (run66 lesson): if the picker is still open for any
# reason, close it before the About/plugin segments search the home
# list - otherwise their row searches scroll the dialog instead.
dump_ui debt_colors_guard
if visible_has debt_colors_guard "^Cancel$"; then
  log "debt color picker still open after colors segment; closing via Cancel"
  visible_tap debt_colors_guard "^Cancel$" && sleep 1
fi

# ---------- 2. About -> privacy page + license full list ----------
ABOUT_OK=0; PRIVACY_OK=0; LICENSE_OK=0; LICENSE_ROWS=0; LICENSE_BOTTOM=0
if tap_home_row "^About$|^\\u5173\\u4e8e$" about; then
  collect_scroll about debt_about "$EV/debt_about_union.txt" 8
  if grep -qE "Privacy policy|\\u9690\\u79c1\\u653f\\u7b56" "$EV/debt_about_union.txt" 2>/dev/null || \
     python3 "$HELPER" distinct-count "$EV/debt_about_union.txt" "Privacy policy|\\u9690\\u79c1\\u653f\\u7b56" 2>/dev/null | grep -qv '^0$'; then
    ABOUT_OK=1
  fi
  # grep -E does not expand \u; the python count above is the
  # real test, this log line is the evidence.
  log "ABOUT_OK=$ABOUT_OK privacy_row_count=$(python3 "$HELPER" distinct-count "$EV/debt_about_union.txt" "Privacy policy|\\u9690\\u79c1\\u653f\\u7b56" 2>/dev/null || echo '?') licenses_row_count=$(python3 "$HELPER" distinct-count "$EV/debt_about_union.txt" "Open source licenses|\\u5f00\\u6e90\\u8f6f\\u4ef6\\u8bb8\\u53ef\\u8bc1" 2>/dev/null || echo '?')"
  if tap_page_row "^Privacy policy$|^\\u9690\\u79c1\\u653f\\u7b56$" privacy_row 16; then
    sleep 2
    collect_scroll privacy debt_privacy "$EV/debt_privacy_union.txt" 10
    # Markers from PrivacyFragment.PRIVACY_TEXT (title, date,
    # version, local_blind cloud-vision wording, spike150 shard
    # download wording). The page is one big TextView, so the
    # dump union carries the whole text even when only the top
    # is in the shot; shots show the layout. spike150: date
    # 2026-12-30 / version 3.32.150 / shard-file-name markers
    # updated locally -- push this script together with the
    # spike150 package (sentinel flipped to 3.32.150
    # (20270239) in the spike150 push round),
    # not before it (the 3.32.149 package still shows the
    # 2026-12-29 no_url text). spike151: sentinel flipped to
    # 3.32.151 (20270240) in the spike151 push round, but the
    # privacy markers deliberately STAY 2026-12-30 / 3.32.150:
    # spike151 adds no new network surface, so the page still
    # reads "applies from 3.32.150" -- do not fake a 3.32.151
    # privacy marker here.
    p_title=$(python3 "$HELPER" distinct-count "$EV/debt_privacy_union.txt" "\\u7075\\u7280\\u8f93\\u5165\\u6cd5\\u9690\\u79c1\\u8bf4\\u660e" 2>/dev/null || echo 0)
    p_date=$(python3 "$HELPER" distinct-count "$EV/debt_privacy_union.txt" "2026-12-30" 2>/dev/null || echo 0)
    p_cloud=$(python3 "$HELPER" distinct-count "$EV/debt_privacy_union.txt" "\\u4e91\\u7aef\\u89c6\\u89c9" 2>/dev/null || echo 0)
    p_version=$(python3 "$HELPER" distinct-count "$EV/debt_privacy_union.txt" "3\.32\.150" 2>/dev/null || echo 0)
    p_local=$(python3 "$HELPER" distinct-count "$EV/debt_privacy_union.txt" "\\u5206\\u7247\\u6587\\u4ef6\\u540d" 2>/dev/null || echo 0)
    log "debt privacy markers title=$p_title date=$p_date version=$p_version cloud_vision=$p_cloud local_shard=$p_local"
    if [ "${p_title:-0}" -ge 1 ] && [ "${p_date:-0}" -ge 1 ] && [ "${p_version:-0}" -ge 1 ] && [ "${p_cloud:-0}" -ge 1 ] && [ "${p_local:-0}" -ge 1 ]; then
      PRIVACY_OK=1
    fi
    back_guarded privacy_back || true
  fi
  if tap_page_row "^Open source licenses$|^\\u5f00\\u6e90\\u8f6f\\u4ef6\\u8bb8\\u53ef\\u8bc1$" licenses_row 16; then
    sleep 3
    collect_scroll license debt_license "$EV/debt_license_union.txt" 40
    LICENSE_BOTTOM=$COLLECT_BOTTOM
    LICENSE_ROWS=$(python3 "$HELPER" distinct-count "$EV/debt_license_union.txt" "^[A-Za-z0-9_.\\-]+:[A-Za-z0-9_.\\-]+:[0-9]|^[A-Za-z0-9_.\\-]+/[A-Za-z0-9_.\\-]+:[0-9]" 2>/dev/null || echo 0)
    explicit=0
    # spike149: +llama.cpp/Qwen2.5 explicit license rows (11
    # markers, threshold 10 keeps the one-miss allowance of
    # the old 7/8; push together with the spike149 build).
    for marker in "Lucide" "English word lists" "sherpa-onnx" "X-ASR" \
                  "PaddleOCR" "RapidOCR" "Bergamot Translator" "JMdict" \
                  "llama.cpp" "Qwen2.5-1.5B-Instruct" \
                  "本地军师模型"; do
      c=$(python3 "$HELPER" distinct-count "$EV/debt_license_union.txt" "$marker" 2>/dev/null || echo 0)
      log "debt license explicit row [$marker] count=$c"
      [ "${c:-0}" -ge 1 ] && explicit=$((explicit + 1))
    done
    log "debt license explicit=$explicit/11 library_rows=$LICENSE_ROWS bottom=$LICENSE_BOTTOM"
    if [ "$explicit" -ge 10 ] && [ "${LICENSE_ROWS:-0}" -ge 60 ] && [ "$LICENSE_BOTTOM" = "1" ]; then
      LICENSE_OK=1
    fi
    back_guarded license_back || true
  fi
fi
log "ABOUT flags about=$ABOUT_OK privacy=$PRIVACY_OK license=$LICENSE_OK rows=$LICENSE_ROWS bottom=$LICENSE_BOTTOM"

# ---------- 3. Plugin consent + management license rows ----------
CONSENT_OK=0; CONSENT_LIC_OK=0; MANAGE_OK=0; MANAGE_LIC_OK=0; CLEANUP_OK=0
PROBE_ZIP="/tmp/lingxi-bench-license-probe.zip"
python3 - "$PROBE_ZIP" <<'PYEOF'
import hashlib, json, sys, zipfile
main_js = b'"use strict";\nglobalThis.onLoad = function () {};\n'
license_txt = (b"BENCH-LICENSE-PROBE-MIT\n\nMIT License\n\n"
               b"Copyright (c) 2026 Lingxi bench\n\n"
               b"Permission is hereby granted, free of charge, to any person "
               b"obtaining a copy of this software and associated documentation "
               b"files, to deal in the Software without restriction.\n")
manifest = {
    "format": "lingxi-script-plugin",
    "schemaVersion": 2,
    "id": "com.lingxi.bench.licenseprobe",
    "name": "Bench License Probe",
    "version": "1.0.0",
    "entry": "main.js",
    "apiVersion": 1,
    "minHostVersion": 20270133,
    "buildSeq": 1,
    "type": ["tool"],
    "permissions": [],
    "license": "MIT",
    "author": "Lingxi bench",
    "privacy": "Bench probe. Collects nothing, uploads nothing.",
    "files": {
        "main.js": hashlib.sha256(main_js).hexdigest(),
        "LICENSE": hashlib.sha256(license_txt).hexdigest(),
    },
}
with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED) as zf:
    zf.writestr("manifest.json", json.dumps(manifest, indent=2).encode())
    zf.writestr("main.js", main_js)
    zf.writestr("LICENSE", license_txt)
print("probe zip written")
PYEOF
adb push "$PROBE_ZIP" /sdcard/Download/lingxi-bench-license-probe.zip >/dev/null 2>&1
# Pushed files are not in MediaStore until scanned; the SAF
# picker lists Downloads through the provider (check_theme's
# file was created by SAF itself). Best-effort scan triggers.
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE \
  -d file:///sdcard/Download/lingxi-bench-license-probe.zip >/dev/null 2>&1
adb shell content call --uri content://media --method scan_volume \
  --arg external_primary >/dev/null 2>&1
sleep 2
log "debt probe zip pushed: $(adb shell ls -la /sdcard/Download/lingxi-bench-license-probe.zip 2>&1 | tr -d '\r')"

delete_probe() { # $1 = label; assumes management page is open
  if tap_page_row "^Delete$|^\\u5220\\u9664$" "probe_delete_$1" 16; then
    sleep 2
    dump_ui "debt_probe_delete_confirm_$1"
    shot "debt_probe_delete_confirm_$1"
    if visible_tap "debt_probe_delete_confirm_$1" "^Delete$|^\\u5220\\u9664$"; then
      sleep 3
      dump_ui "debt_probe_deleted_$1"
      if dump_has "debt_probe_deleted_$1" "Bench License Probe"; then
        log "debt probe still listed after delete ($1)"
        return 1
      fi
      log "debt probe deleted ($1)"
      return 0
    fi
  fi
  log "debt probe delete NOT completed ($1)"
  return 1
}

if tap_home_row "^Script plugins$|^\\u811a\\u672c\\u63d2\\u4ef6$" script_plugins; then
  sleep 2
  dump_ui debt_plugin_manage_before
  shot debt_plugin_manage_before
  if dump_has debt_plugin_manage_before "Bench License Probe"; then
    log "debt probe already installed (warm bench) - deleting before import"
    delete_probe warm || true
  fi
  if tap_page_row "Import plugin package|\\u5bfc\\u5165\\u63d2\\u4ef6\\u5305" import_btn 8; then
    sleep 3
    dump_ui debt_plugin_picker
    shot debt_plugin_picker
    log "debt picker visible texts:"
    $UI all-text "$EV/debt_plugin_picker.xml" 2>/dev/null | head -25 | tee -a "$EV/results.txt" || true
    PICKED=0
    for attempt in 1 2 3; do
      dump_ui "debt_plugin_pick_$attempt"
      if visible_tap "debt_plugin_pick_$attempt" "lingxi-bench-license-probe"; then
        PICKED=1; log "debt probe file picked (attempt $attempt)"; break
      fi
      if [ "$attempt" = "1" ] && visible_tap "debt_plugin_pick_$attempt" "^Downloads$"; then
        log "debt picker: opened Downloads root"
        sleep 2; continue
      fi
      scroll_settings_toward_bottom "$CX" "$SH"
    done
    if [ "$PICKED" = "1" ]; then
      # Consent dialog (parse first, nothing lands yet).
      for i in $(seq 1 10); do
        sleep 2
        dump_ui debt_plugin_consent
        dump_has debt_plugin_consent "Install plugin" && break
        dump_has debt_plugin_consent "Bench License Probe" && break
      done
      # License line + View license button must be VISIBLE in
      # the shot; scroll the dialog column if they sit low.
      for i in 1 2 3 4; do
        dump_ui debt_plugin_consent
        if visible_has debt_plugin_consent "License: MIT|\\u8bb8\\u53ef\\uff1aMIT" && \
           visible_has debt_plugin_consent "^View license$|^\\u67e5\\u770b\\u8bb8\\u53ef$"; then
          break
        fi
        scroll_settings_toward_bottom "$CX" "$SH"
      done
      shot debt_plugin_consent
      if dump_has debt_plugin_consent "Bench License Probe" && \
         dump_has debt_plugin_consent "Author: Lingxi bench|\\u4f5c\\u8005\\uff1aLingxi bench" && \
         visible_has debt_plugin_consent "License: MIT|\\u8bb8\\u53ef\\uff1aMIT"; then
        CONSENT_OK=1
      fi
      log "CONSENT_OK=$CONSENT_OK"
      if tap_page_row "^View license$|^\\u67e5\\u770b\\u8bb8\\u53ef$" consent_view_license 6; then
        sleep 2
        dump_ui debt_plugin_consent_license
        shot debt_plugin_consent_license
        if dump_has debt_plugin_consent_license "BENCH-LICENSE-PROBE-MIT"; then
          CONSENT_LIC_OK=1
        fi
        log "CONSENT_LIC_OK=$CONSENT_LIC_OK"
        dump_ui debt_plugin_consent_license_ok
        visible_tap debt_plugin_consent_license_ok "^OK$" || back_guarded consent_license_ok || true
        sleep 2
      fi
      # Install from the consent dialog.
      dump_ui debt_plugin_install
      if visible_tap debt_plugin_install "^Install$|^\\u5b89\\u88c5$"; then
        log "debt consent Install tapped"
        sleep 4
      else
        log "debt consent Install button NOT found; visible texts:"
        $UI all-text "$EV/debt_plugin_install.xml" 2>/dev/null | head -25 | tee -a "$EV/results.txt" || true
      fi
      # Management page: record row with author/license lines.
      for i in 1 2 3 4 5 6; do
        dump_ui debt_plugin_manage
        if visible_has debt_plugin_manage "License: MIT|\\u8bb8\\u53ef\\uff1aMIT" && \
           visible_has debt_plugin_manage "^View license$|^\\u67e5\\u770b\\u8bb8\\u53ef$"; then
          break
        fi
        scroll_settings_toward_bottom "$CX" "$SH"
      done
      shot debt_plugin_manage
      if dump_has debt_plugin_manage "Bench License Probe" && \
         visible_has debt_plugin_manage "License: MIT|\\u8bb8\\u53ef\\uff1aMIT"; then
        MANAGE_OK=1
      fi
      log "MANAGE_OK=$MANAGE_OK"
      if tap_page_row "^View license$|^\\u67e5\\u770b\\u8bb8\\u53ef$" manage_view_license 8; then
        sleep 2
        dump_ui debt_plugin_manage_license
        shot debt_plugin_manage_license
        if dump_has debt_plugin_manage_license "BENCH-LICENSE-PROBE-MIT"; then
          MANAGE_LIC_OK=1
        fi
        log "MANAGE_LIC_OK=$MANAGE_LIC_OK"
        dump_ui debt_plugin_manage_license_ok
        visible_tap debt_plugin_manage_license_ok "^OK$" || back_guarded manage_license_ok || true
        sleep 2
      fi
      if delete_probe cleanup; then CLEANUP_OK=1; fi
    else
      log "debt probe file NOT picked in SAF picker"
      back_guarded picker_back || true
    fi
  fi
fi
adb shell rm -f /sdcard/Download/lingxi-bench-license-probe.zip >/dev/null 2>&1
log "PLUGIN flags consent=$CONSENT_OK consent_license=$CONSENT_LIC_OK manage=$MANAGE_OK manage_license=$MANAGE_LIC_OK cleanup=$CLEANUP_OK"

# ---------- 4. Old-id migration probe (not provable here) ----------
MIGRATION_OK=0
RUN_AS_OUT=$(adb shell run-as "$PKG" ls shared_prefs 2>&1 | tr -d '\r' | head -1)
case "$RUN_AS_OUT" in
  *not\ debuggable*|*unknown\ package*|*"Permission denied"*|"")
    MIGRATION_PROBE="run_as_denied"
    ;;
  *)
    MIGRATION_PROBE="run_as_ok_unseeded"
    ;;
esac
# Only the probe outcome is logged; pref contents are never
# read into evidence (they can hold user keys).
log "MIGRATION_PROBE=$MIGRATION_PROBE (old-id seeding needs private shared_prefs write; migration NOT proven on this bench)"

# Diag privacy: probe identity must not leak into diag lines.
PRIVACY_DIAG_OK=1
if adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -qi "licenseprobe"; then
  PRIVACY_DIAG_OK=0
  log "privacy leak in diag: licenseprobe"
fi

# ---------- 5. Shot validation + verdict ----------
REQUIRED="debt_diag_1 debt_colors_1 debt_about_1 debt_privacy_1 debt_license_1 debt_plugin_consent debt_plugin_consent_license debt_plugin_manage debt_plugin_manage_license"
SHOTS_OK=0; SHOTS_TOTAL=0; SEEN_SHA=""
for s in $REQUIRED; do
  SHOTS_TOTAL=$((SHOTS_TOTAL + 1))
  bytes=0; [ -f "$EV/$s.png" ] && bytes=$(wc -c <"$EV/$s.png")
  magic=$(head -c 4 "$EV/$s.png" 2>/dev/null | od -An -tx1 | tr -d ' \n')
  sha=$(sha256sum "$EV/$s.png" 2>/dev/null | cut -d' ' -f1)
  if [ "${bytes:-0}" -ge 15000 ] && [ "$magic" = "89504e47" ]; then
    case " $SEEN_SHA " in
      *" $sha "*) log "DEBT_SHOT_BAD $s.png duplicate sha of an earlier required shot" ;;
      *) SHOTS_OK=$((SHOTS_OK + 1)); SEEN_SHA="$SEEN_SHA $sha" ;;
    esac
  else
    log "DEBT_SHOT_BAD $s.png bytes=$bytes magic=$magic"
  fi
done
log "DEBT_SHOTS ok=$SHOTS_OK/$SHOTS_TOTAL"
log "DEBT_FLAGS sentinel=$SENTINEL_OK colors_new=$COLORS_NEW_OK colors_apply=$COLORS_APPLY_OK colors_restore=$COLORS_RESTORE_OK about=$ABOUT_OK privacy=$PRIVACY_OK license_list=$LICENSE_OK license_rows=$LICENSE_ROWS license_bottom=$LICENSE_BOTTOM consent=$CONSENT_OK consent_license=$CONSENT_LIC_OK manage=$MANAGE_OK manage_license=$MANAGE_LIC_OK cleanup=$CLEANUP_OK migration=$MIGRATION_OK migration_probe=$MIGRATION_PROBE privacy_diag=$PRIVACY_DIAG_OK shots=$SHOTS_OK/$SHOTS_TOTAL"

# Leave the settings list at the top for the next check.
adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
sleep 2
settings_scroll_to_top "$CX" "$SH" debt_end || true

VERDICT_DONE=1
if [ "$SENTINEL_OK" = "1" ] && [ "$COLORS_NEW_OK" = "1" ] && \
   [ "$COLORS_APPLY_OK" = "1" ] && [ "$COLORS_RESTORE_OK" = "1" ] && \
   [ "$ABOUT_OK" = "1" ] && [ "$PRIVACY_OK" = "1" ] && \
   [ "$LICENSE_OK" = "1" ] && [ "$CONSENT_OK" = "1" ] && \
   [ "$CONSENT_LIC_OK" = "1" ] && [ "$MANAGE_OK" = "1" ] && \
   [ "$MANAGE_LIC_OK" = "1" ] && [ "$CLEANUP_OK" = "1" ] && \
   [ "$PRIVACY_DIAG_OK" = "1" ] && [ "$SHOTS_OK" = "$SHOTS_TOTAL" ]; then
  log "VERDICT debt: PASS (screenshot segments only: license full list, color new names visible + apply/restore, privacy page, plugin consent/manage license rows + disclosures; migration=0 NOT covered - old-id seeding impossible on this bench, see DEBT_FLAGS; adjudicator must eyeball debt_*.png)"
else
  log "VERDICT debt: FAIL (see DEBT_FLAGS and debt_*.png; migration=0 is expected on this bench and is not the failure cause by itself)"
fi
