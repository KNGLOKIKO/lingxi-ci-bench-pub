#!/usr/bin/env bash
# Check: store revocation true drill (prep 2026-12-24, plan:
# store-revocation-drill-plan-2026-12-24.md). Phase is detected
# from the LIVE signed index by revocation content, not by a
# fixed sequence list: drill while the three drill entries are
# revoked (warn/block-install/disable; sequences 2, then 4 on
# re-run), recovery/steady while the index carries zero
# revocations at any sequence (recovery 3/5, steady renewals
# 6+; phrases only). Any other revocation set stays unknown
# and FAILs, so a real unexpected revocation is never waved
# through as recovery.
# Drill phase, fresh emulator: local-import the drill-disable
# package through the real SAF picker BEFORE opening the store
# page (store-page open is the only revocation trigger;
# local import does not consult revocations), prove it enabled,
# then open the store page and prove: warn row text + Install
# enabled + warn install completes + management annotation with
# switch still on; block-install row text + Install disabled +
# tap opens no detail; disable row text + Install disabled +
# management DISABLED/REVOKED + switch locked against manual
# re-open. Recovery phase: phrases row back with Install
# enabled, no drill/revoked text, locally imported drill
# plugin stays enabled with no revoked annotation (the
# removal transition itself needs a pre-disabled device and is
# NOT proven here). Sentinel from the diag pinned section;
# criteria are screenshots + diag store: lines. ASCII-only:
# Chinese UI strings matched with \u escapes (check_debt
# precedent, web-UI push safe). PASS still requires the
# adjudicator to eyeball every revoke_*.png.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK revoke (store revocation drill) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.153 (20270242)}"
EXPECT_SENTINEL="logging enabled version=$EXPECT_VERSION"
log "expected sentinel: $EXPECT_SENTINEL"
[ "${BENCH_SETUP_FAIL:-0}" = "1" ] && log "note: BENCH_SETUP_FAIL=1 - running anyway for evidence"
[ "${BENCH_WIZARD_FAIL:-0}" = "1" ] && log "note: BENCH_WIZARD_FAIL=1 - running anyway for evidence"

VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT revoke: INCONCLUSIVE (script aborted before verdict section; see log above)"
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
HELPER="$(mktemp /tmp/revoke_ui.XXXXXX.py)"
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

shot() { # $1 = basename (revoke_*)
  snap "$1"
  local bytes=0 sha="none"
  [ -f "$EV/$1.png" ] && bytes=$(wc -c <"$EV/$1.png")
  [ -f "$EV/$1.png" ] && sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "REVOKE_SHOT $1.png bytes=$bytes sha256=$sha"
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
  dump_ui "revoke_hide_$1"
  if dump_has "revoke_hide_$1" "Type text|\\u8f93\\u5165\\u6587\\u672c"; then
    log "revoke hiding overlay/keyboard before row search ($1)"
    back_guarded "hide_$1" || true
    adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
    sleep 3
    dump_ui "revoke_hide_${1}_after"
    if dump_has "revoke_hide_${1}_after" "All apps"; then
      log "revoke launcher after hide ($1) - relaunching settings"
      adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
      sleep 3
    fi
  fi
}

settings_root_ok() { # $1 = dump basename (check_visual strict root)
  dump_has "$1" "Appearance" && dump_has "$1" "Keyboard style|Schemata|Candidates window"
}

# run112: check_store left the app on the Virtual keyboard
# subpage (its self-test rows live there) and clear-top relaunch
# does not pop that fragment. lib is_settings_home substring-
# matched the subpage's own "User dictionary and clipboard
# self-test" row, so settings_subpage_marker stayed empty, no
# Back ever fired, and the search scrolled the subpage up 12
# passes (cap) then down to its bottom and declared the home
# rows absent. Guards mirror the run102/108-proven shape:
# home evidence is anchored exact destination rows only (never
# substring self-test rows); the Virtual keyboard subpage is
# backed out of explicitly; marker backs are not limited to
# the first passes but never fire while home rows are visible;
# after any Back the search resets upward and relaunches if
# Back left the app; the toward-top cap covers the full home
# list and a bottom stall flips upward once instead of
# declaring the row absent. Criteria elsewhere unchanged.
settings_home_list_evidence() { # $1 dump file; 0 if home rows visible
  $UI find-text "$1" "^Appearance$|^Keyboard style$|^Schemata$|^Candidates window$|^User dictionary$|^Profile$|^Advanced$|^Plugin store$|^Script plugins$|^About$|^\\u5019\\u9009\\u7a97\\u53e3$|^\\u5019\\u9078\\u8996\\u7a97$|^\\u7528\\u6237\\u8bcd\\u5178$|^\\u4f7f\\u7528\\u8005\\u8a5e\\u5178$|^\\u9ad8\\u7ea7$|^\\u9032\\u968e$|^\\u63d2\\u4ef6\\u5546\\u5e97$|^\\u811a\\u672c\\u63d2\\u4ef6$|^\\u8173\\u672c\\u63d2\\u4ef6$|^\\u5173\\u4e8e$|^\\u95dc\\u65bc$" >/dev/null 2>&1
}

# Bash dynamic scoping: assigns tap_home_row's locals.
reset_home_search() {
  dir="up"; top_passes=0; prev_hash=""; stalls=0; flipped=0
}

# Tap a settings-HOME row: clear-top relaunch, hide overlay,
# search toward the top first then downward (run #37 order
# independence), ANR cleared in-flow, launcher relaunched,
# known subpages backed out of (bounded, home-evidence guarded).
tap_home_row() { # $1 = anchored regex, $2 = label
  adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  hide_overlay_reopen "$2"
  local i marker backs=0 dir="up" top_passes=0 prev_hash="" hash="" stalls=0 flipped=0 fg
  for i in $(seq 1 60); do
    dump_ui "revoke_home_${2}_$i"
    if anr_present "$EV/revoke_home_${2}_$i.xml"; then
      log "LAUNCHER_ANR (revoke home row $2 pass $i)"
      save_anr_evidence "$EV/revoke_home_${2}_$i.xml" "revoke_home_${2}_$i"
      clear_anr "$EV/revoke_home_${2}_$i.xml" "revoke_home_${2}_$i" || true
      sleep 1; continue
    fi
    if dump_has "revoke_home_${2}_$i" "All apps"; then
      log "revoke home row ($2 pass $i): launcher seen - relaunching"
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
    if dump_has "revoke_home_${2}_$i" "Glass texture" && \
       dump_has "revoke_home_${2}_$i" "Full theme editor" && \
       ! dump_has "revoke_home_${2}_$i" "APPEARANCE|Color scheme editor"; then
      case "$2" in
        kbstyle_*)
          log "revoke home row ($2 pass $i): already on Keyboard style subpage"
          return 0 ;;
      esac
      if [ "$backs" -lt 4 ]; then
        backs=$((backs + 1))
        log "revoke home row ($2 pass $i): Keyboard style subpage - Back to root ($backs/4)"
        back_guarded "home_${2}_kbstyle" || true
        reset_home_search
        continue
      fi
    fi
    # run74: clear-top relaunch does not pop the Script plugins
    # fragment either, and lib settings_subpage_marker has no
    # entry for it: after the local import the plugin_store
    # search scrolled the manage page (Import plugin package
    # button + drill row) to its bottom and never reached the
    # home list, so the store page (the revocation trigger)
    # never opened and the following store check inherited the
    # same subpage. Back out of the two known plugin subpages
    # explicitly, unless that subpage is the target itself.
    case "$2" in
      script_plugins*) ;;
      *)
        if [ "$backs" -lt 4 ] && dump_has "revoke_home_${2}_$i" \
            "Import plugin package"; then
          backs=$((backs + 1))
          log "revoke home row ($2 pass $i): Script plugins subpage - Back to root ($backs/4)"
          back_guarded "home_${2}_scriptplugins" || true
          reset_home_search
          continue
        fi ;;
    esac
    case "$2" in
      plugin_store*) ;;
      *)
        if [ "$backs" -lt 4 ] && dump_has "revoke_home_${2}_$i" \
            "Refresh index|\\u5237\\u65b0\\u7d22\\u5f15"; then
          backs=$((backs + 1))
          log "revoke home row ($2 pass $i): Plugin store subpage - Back to root ($backs/4)"
          back_guarded "home_${2}_pluginstore" || true
          reset_home_search
          continue
        fi ;;
    esac
    # run112: Virtual keyboard subpage explicit back-out (see
    # header note above settings_home_list_evidence). Title plus
    # a VK-only row, and no anchored home row co-visible, so a
    # home window that merely shows the "Virtual keyboard"
    # destination row never backs. Targets here are home rows
    # only (Script plugins / Plugin store), never VK rows.
    if [ "$backs" -lt 4 ] && \
       dump_has "revoke_home_${2}_$i" "^Virtual keyboard$|\\u865a\\u62df\\u952e\\u76d8|\\u865b\\u64ec\\u9375\\u76e4" && \
       dump_has "revoke_home_${2}_$i" "Glide typing|Horizontal candidate style|Enable landscape mode|Vibrate on key press|Plugin store self-test|Sentence grammar \\(experimental\\)|Floating keyboard|Monet dynamic colour|JEV local strategist model" && \
       ! settings_home_list_evidence "$EV/revoke_home_${2}_$i.xml"; then
      backs=$((backs + 1))
      log "revoke home row ($2 pass $i): Virtual keyboard subpage - Back to root ($backs/4)"
      back_guarded "home_${2}_virtualkeyboard" || true
      reset_home_search
      fg="$(fg_package)"
      if [ -n "$fg" ] && [ "$fg" != "$PKG" ]; then
        log "revoke home row ($2): Back left settings (fg=$fg) - relaunching MainActivity"
        adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
        sleep 3
      fi
      continue
    fi
    if visible_tap "revoke_home_${2}_$i" "$1"; then
      log "revoke home row tapped ($2 pass $i dir=$dir)"; sleep 2; return 0
    fi
    # run67: clear-top relaunch does not pop the About fragment,
    # and the lib marker set has no About entry - back out of a
    # known About subpage explicitly (never when About is target).
    if [ "$2" != "about" ] && [ "$backs" -lt 4 ] && dump_has "revoke_home_${2}_$i" "Check for app updates"; then
      backs=$((backs + 1))
      log "revoke home row ($2 pass $i): About subpage - Back to root ($backs/4)"
      back_guarded "home_${2}_about" || true
      reset_home_search
      continue
    fi
    # run67: launcher dump has no "All apps" text on this image;
    # a dump with no app-package nodes means we left the app.
    if ! grep -q 'package="com.lingxi.inputmethod"' "$EV/revoke_home_${2}_$i.xml" 2>/dev/null; then
      log "revoke home row ($2 pass $i): outside app - relaunching"
      adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
      sleep 3; continue
    fi
    marker="$(settings_subpage_marker "$EV/revoke_home_${2}_$i.xml")"
    # run67/run112: home list itself carries a Clipboard row;
    # the lib marker can false-positive on a home dump and Back
    # exits the app. Never marker-back while anchored home rows
    # are visible; otherwise back at any pass (the old first-2-
    # passes limit missed a subpage entered later), reset the
    # search upward, and relaunch if Back left the app.
    if [ -n "$marker" ] && [ "$backs" -lt 4 ]; then
      if settings_home_list_evidence "$EV/revoke_home_${2}_$i.xml"; then
        log "revoke home row ($2 pass $i): marker=$marker but home-list rows visible - not Back, searching on"
      else
        backs=$((backs + 1))
        log "revoke home row ($2 pass $i): subpage marker=$marker - Back to root ($backs/4)"
        back_guarded "home_${2}_subpage" || true
        reset_home_search
        fg="$(fg_package)"
        if [ -n "$fg" ] && [ "$fg" != "$PKG" ]; then
          log "revoke home row ($2): Back left settings (fg=$fg) - relaunching MainActivity"
          adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
          sleep 3
        fi
        continue
      fi
    fi
    hash="$(sha256sum "$EV/revoke_home_${2}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; then stalls=$((stalls + 1)); else stalls=0; fi
    if [ "$dir" = "up" ] && { [ "$top_passes" -ge 24 ] || { [ "$top_passes" -ge 1 ] && [ "$stalls" -ge 3 ]; }; }; then
      dir="down"; prev_hash=""; stalls=0
      log "revoke home row ($2): top reached after $top_passes toward-top pass(es) - searching downward"
    elif [ "$dir" = "down" ] && [ "$stalls" -ge 3 ]; then
      if [ "$flipped" = "0" ]; then
        reset_home_search; flipped=1
        log "revoke home row ($2): bottom reached (dump unchanged x3) - flipping upward once"
      else
        log "revoke home row ($2): bottom reached again (dump unchanged x3) - row absent"
        break
      fi
    fi
    prev_hash="$hash"
    if [ "$dir" = "up" ]; then
      top_passes=$((top_passes + 1)); scroll_settings_toward_top "$CX" "$SH"
    else
      scroll_settings_toward_bottom "$CX" "$SH"
    fi
  done
  log "revoke home row NOT found ($2)"
  return 1
}

# Tap a row on the CURRENT page (subpage/dialog/manage column):
# no relaunch (that would leave the page), visible taps only,
# toward-top passes first in case the page is left scrolled.
tap_page_row() { # $1 = regex, $2 = label, $3 = max passes (default 24)
  local i dir="up" up_passes=0 prev_hash="" hash="" stalls=0 max="${3:-24}"
  for i in $(seq 1 "$max"); do
    dump_ui "revoke_page_${2}_$i"
    if anr_present "$EV/revoke_page_${2}_$i.xml"; then
      log "LAUNCHER_ANR (revoke page row $2 pass $i)"
      save_anr_evidence "$EV/revoke_page_${2}_$i.xml" "revoke_page_${2}_$i"
      clear_anr "$EV/revoke_page_${2}_$i.xml" "revoke_page_${2}_$i" || true
      sleep 1; continue
    fi
    if visible_tap "revoke_page_${2}_$i" "$1"; then
      log "revoke page row tapped ($2 pass $i dir=$dir)"; sleep 2; return 0
    fi
    hash="$(sha256sum "$EV/revoke_page_${2}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; then stalls=$((stalls + 1)); else stalls=0; fi
    if [ "$dir" = "up" ] && { [ "$up_passes" -ge 6 ] || { [ "$up_passes" -ge 1 ] && [ "$stalls" -ge 2 ]; }; }; then
      dir="down"; prev_hash=""; stalls=0
      log "revoke page row ($2): top reached - searching downward"
    elif [ "$dir" = "down" ] && [ "$stalls" -ge 3 ]; then
      log "revoke page row ($2): bottom reached (dump unchanged x3) - row absent"
      break
    fi
    prev_hash="$hash"
    if [ "$dir" = "up" ]; then
      up_passes=$((up_passes + 1)); scroll_settings_toward_top "$CX" "$SH"
    else
      scroll_settings_toward_bottom "$CX" "$SH"
    fi
  done
  log "revoke page row NOT found ($2)"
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
    dump_ui "revoke_collect_${label}_$i"
    $UI all-text "$EV/revoke_collect_${label}_$i.xml" 2>/dev/null >>"$union" || true
    hash="$(sha256sum "$EV/revoke_collect_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; then
      stalls=$((stalls + 1))
      log "revoke collect ($label pass $i): dump unchanged stall=$stalls"
      if [ "$stalls" -ge 2 ]; then COLLECT_BOTTOM=1; break; fi
    else
      stalls=0; n=$((n + 1))
      shot "${prefix}_$n"
    fi
    prev_hash="$hash"
    COLLECT_PASSES=$i
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  log "revoke collect ($label): passes=$COLLECT_PASSES shots=$n bottom=$COLLECT_BOTTOM union_lines=$(wc -l <"$union" 2>/dev/null || echo 0)"
}


# ---------- revoke-specific helpers ----------
diag_count() {
  local n
  n=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -cF "$1" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}
diag_count_re() {
  local n
  n=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -cE "$1" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}
wait_diag_re_gt() { # $1 regex $2 baseline $3 timeout $4 label
  local waited=0
  while [ "$waited" -lt "$3" ]; do
    if [ "$(diag_count_re "$1")" -gt "$2" ]; then
      log "diag proven ($4): $1"; return 0
    fi
    sleep 5; waited=$((waited + 5))
  done
  log "diag NOT proven ($4): $1 after ${3}s"
  adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -E "store:" | tail -20 | \
    while IFS= read -r line; do log "REVOKE_DIAG $line"; done
  return 1
}

HELPER2="$(mktemp /tmp/revoke_row.XXXXXX.py)"
cat >"$HELPER2" <<'PYEOF'
import re, sys
import xml.etree.ElementTree as ET

def load(p):
    return ET.parse(p).getroot()

def bounds(n):
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds") or "")
    return tuple(map(int, m.groups())) if m else None

def centre(b):
    return ((b[0] + b[2]) // 2, (b[1] + b[3]) // 2) if b else None

cmd = sys.argv[1]
if cmd == "button-after":
    # dump markerRegex buttonRegex -> "enabled x y" for the first
    # Button after the marker node in document order. The store
    # ScrollView dump composes off-screen rows, so enabled state
    # is readable even below the fold; x y may be off-screen.
    root = load(sys.argv[2])
    marker = re.compile(sys.argv[3], re.IGNORECASE)
    btn = re.compile(sys.argv[4], re.IGNORECASE)
    seen = False
    for n in root.iter("node"):
        if not seen:
            if marker.search(n.get("text") or ""):
                seen = True
            continue
        if (n.get("class") or "").endswith("Button") and \
                btn.search(n.get("text") or ""):
            c = centre(bounds(n))
            print(n.get("enabled") or "unknown",
                  c[0] if c else -1, c[1] if c else -1)
            sys.exit(0)
    sys.exit(1)
elif cmd == "switch-after":
    # dump idSubstring -> "checked enabled x y" for the first
    # Switch after the node carrying the plugin id (management
    # row: enable switch is the only switch, no permissions).
    root = load(sys.argv[2])
    needle = sys.argv[3]
    seen = False
    for n in root.iter("node"):
        if not seen:
            if needle in (n.get("text") or ""):
                seen = True
            continue
        if (n.get("class") or "").endswith("Switch"):
            c = centre(bounds(n))
            print(n.get("checked") or "unknown",
                  n.get("enabled") or "unknown",
                  c[0] if c else -1, c[1] if c else -1)
            sys.exit(0)
    sys.exit(1)
sys.exit(2)
PYEOF

button_after() { # $1 dump basename $2 marker regex -> "enabled x y"
  python3 "$HELPER2" button-after "$EV/$1.xml" "$2" \
    "^Install$|^\u5b89\u88c5$" 2>/dev/null
}
switch_after() { # $1 dump basename $2 plugin id
  python3 "$HELPER2" switch-after "$EV/$1.xml" "$2" 2>/dev/null
}

# Scroll the current page until $2 is visible, then dump $1.
scroll_until_visible() { # $1 dump basename $2 regex $3 label
  local i
  for i in 1 2 3 4 5 6 7 8; do
    dump_ui "$1"
    if visible_has "$1" "$2"; then return 0; fi
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  dump_ui "$1"
  log "scroll_until_visible NOT visible ($3): $2"
  return 1
}


union_has() { # $1 union file $2 python regex (\\u escapes ok)
  python3 - "$1" "$2" <<'PYEOF' 2>/dev/null
import re, sys
try:
    text = open(sys.argv[1], encoding="utf-8", errors="ignore").read()
except Exception:
    sys.exit(1)
sys.exit(0 if re.search(sys.argv[2], text) else 1)
PYEOF
}

# Local-import the drill-disable package through the real SAF
# picker (check_debt shape). Management page must not have
# visited the store page before this in drill phase: opening
# the store page is the revocation trigger.
import_drill_disable() {
  local zip=/tmp/lingxi-drill-disable-1.0.0.zip
  if curl -fsSL --max-time 60 \
      "https://dl.5202014.xyz/f/lingxiplugin-drill-disable/lingxi-drill-disable-1.0.0.zip" \
      -o "$zip" 2>/dev/null; then
    local sha
    sha=$(sha256sum "$zip" | cut -d' ' -f1)
    log "drill-disable zip downloaded sha256=$sha"
    [ "$sha" = "92f0ac98cb41901231b08185684e83bbfdeb4142078f9da645d1efc79ccd6f7e" ] \
      || { log "drill-disable zip sha MISMATCH"; return 1; }
  else
    log "drill-disable zip download FAILED"
    return 1
  fi
  adb push "$zip" /sdcard/Download/lingxi-drill-disable-1.0.0.zip >/dev/null 2>&1
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE \
    -d file:///sdcard/Download/lingxi-drill-disable-1.0.0.zip >/dev/null 2>&1
  adb shell content call --uri content://media --method scan_volume \
    --arg external_primary >/dev/null 2>&1
  sleep 2
  tap_home_row "^Script plugins$|^\u811a\u672c\u63d2\u4ef6$" script_plugins || return 1
  sleep 2
  dump_ui revoke_manage_pre
  if dump_has revoke_manage_pre "com.lingxi.drill.disable"; then
    log "drill-disable already installed (warm bench)"
    return 0
  fi
  tap_page_row "Import plugin package|\u5bfc\u5165\u63d2\u4ef6\u5305" import_btn 8 || return 1
  sleep 3
  dump_ui revoke_picker; shot revoke_picker
  local picked=0 attempt
  for attempt in 1 2 3; do
    dump_ui "revoke_pick_$attempt"
    if visible_tap "revoke_pick_$attempt" "lingxi-drill-disable"; then
      picked=1; log "drill-disable file picked (attempt $attempt)"; break
    fi
    if [ "$attempt" = "1" ] && visible_tap "revoke_pick_$attempt" "^Downloads$"; then
      log "picker: opened Downloads root"; sleep 2; continue
    fi
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  [ "$picked" = "1" ] || { log "drill-disable file NOT picked"; return 1; }
  local i
  for i in $(seq 1 10); do
    sleep 2
    dump_ui revoke_consent
    dump_has revoke_consent "Install plugin" && break
  done
  shot revoke_consent
  dump_ui revoke_consent_install
  if visible_tap revoke_consent_install "^Install$|^\u5b89\u88c5$"; then
    log "consent Install tapped"; sleep 4
  else
    log "consent Install button NOT found"; return 1
  fi
  dump_ui revoke_import_result
  if dump_has revoke_import_result "Plugin installed|\u63d2\u4ef6\u5df2\u5b89\u88c5"; then
    shot revoke_import_result
    visible_tap revoke_import_result "^OK$" || true
    sleep 2
  fi
  dump_ui revoke_manage_pre
  dump_has revoke_manage_pre "com.lingxi.drill.disable"
}

# ---------- 0. Phase detection from the live index ----------
PHASE="unknown"; LIVE_SEQ="?"
PHASE_LINE=$(python3 - <<'PYEOF' 2>/dev/null
import base64, json, urllib.request
req = urllib.request.Request(
    "https://dl.5202014.xyz/f/lingxipluginindex/root.json",
    headers={"Cache-Control": "no-cache",
             "User-Agent": "Mozilla/5.0 (Linux; Android 14) LingxiBench"})
env = json.load(urllib.request.urlopen(req, timeout=30))
root = json.loads(base64.b64decode(env["payload"]))
revs = root.get("revocations") or []
print(root.get("sequence"), len(revs),
      ",".join(sorted(r.get("action", "?") for r in revs)))
PYEOF
)
log "live index: seq/revocations/actions = ${PHASE_LINE:-fetch-failed}"
LIVE_SEQ=${PHASE_LINE%% *}
case "$LIVE_SEQ" in ''|*[!0-9]*) LIVE_SEQ="?" ;; esac
if [ "$LIVE_SEQ" != "?" ]; then
  case "$PHASE_LINE" in
    *" 3 block-install,disable,warn") PHASE="drill" ;;
    *" 0 "*) PHASE="recovery" ;;
  esac
fi
log "PHASE=$PHASE"
PHASE_OK=0; [ "$PHASE" != "unknown" ] && PHASE_OK=1

SENTINEL_OK=0
[ "$(diag_count "logging enabled version=$EXPECT_VERSION")" -ge 1 ] && SENTINEL_OK=1
log "SENTINEL_OK=$SENTINEL_OK (diag pinned section, $EXPECT_VERSION)"

IMPORT_OK=0; BEFORE_OK=0; STORE_SEQ_OK=0
WARN_ROW_OK=0; WARN_BTN_OK=0; BLOCK_ROW_OK=0; BLOCK_BTN_OK=0
BLOCK_TAP_OK=0; DISABLE_ROW_OK=0; DISABLE_BTN_OK=0
WARN_INSTALL_OK=0; WARN_MANAGE_OK=0; DISABLE_MANAGE_OK=0
SWITCH_LOCK_OK=0; DIAG_REVOKE_OK=0
REC_STORE_OK=0; REC_MANAGE_OK=0

if [ "$PHASE_OK" = "1" ]; then
  # ---------- 1. Local import first (pre-revocation state) ----------
  if import_drill_disable; then IMPORT_OK=1; fi
  log "IMPORT_OK=$IMPORT_OK"
  if [ "$IMPORT_OK" = "1" ]; then
    scroll_until_visible revoke_manage_before \
      "com.lingxi.drill.disable" manage_before || true
    shot revoke_manage_before
    SW_BEFORE=$(switch_after revoke_manage_before "com.lingxi.drill.disable")
    log "drill-disable switch before store visit: $SW_BEFORE"
    case "$SW_BEFORE" in "true true "*) BEFORE_OK=1 ;; esac
  fi
  log "BEFORE_OK=$BEFORE_OK"

  # ---------- 2. Open store page: the revocation trigger ----------
  SEQ_BASE=$(diag_count_re "store: index fetch result=(ok|not_modified) seq=$LIVE_SEQ")
  REVOKE_BASE=$(diag_count "store: index revoke applied=")
  if tap_home_row "^Plugin store$|^\u63d2\u4ef6\u5546\u5e97$" plugin_store; then
    sleep 2
    if wait_diag_re_gt "store: index fetch result=(ok|not_modified) seq=$LIVE_SEQ" \
        "$SEQ_BASE" 60 store_fetch; then
      STORE_SEQ_OK=1
    fi
    sleep 2
    collect_scroll store revoke_store "$EV/revoke_store_union.txt" 8
  fi
  log "STORE_SEQ_OK=$STORE_SEQ_OK"

  if [ "$PHASE" = "drill" ]; then
    # Row texts (union over scrolled dumps) + button states.
    union_has "$EV/revoke_store_union.txt" "Revoked for quality reasons: warn|\u56e0\u8d28\u91cf\u539f\u56e0\u540a\u9500\uff1awarn" 2>/dev/null && WARN_ROW_OK=1
    union_has "$EV/revoke_store_union.txt" "Revoked for license reasons: block-install|\u56e0\u8bb8\u53ef\u539f\u56e0\u540a\u9500\uff1ablock-install" 2>/dev/null && BLOCK_ROW_OK=1
    union_has "$EV/revoke_store_union.txt" "Revoked for security reasons: disable|\u56e0\u5b89\u5168\u539f\u56e0\u540a\u9500\uff1adisable" 2>/dev/null && DISABLE_ROW_OK=1
    # Button enabled states from any collect dump (off-screen
    # rows compose in the dump).
    for d in "$EV"/revoke_collect_store_*.xml; do
      [ -f "$d" ] || continue
      b=$(basename "$d" .xml)
      w=$(button_after "$b" "Revocation drill WARN")
      k=$(button_after "$b" "Revocation drill BLOCK")
      s=$(button_after "$b" "Revocation drill DISABLE")
      log "store buttons ($b): warn=[$w] block=[$k] disable=[$s]"
      case "$w" in "true "*) WARN_BTN_OK=1 ;; esac
      case "$k" in "false "*) BLOCK_BTN_OK=1 ;; esac
      case "$s" in "false "*) DISABLE_BTN_OK=1 ;; esac
    done
    log "WARN_ROW_OK=$WARN_ROW_OK WARN_BTN_OK=$WARN_BTN_OK BLOCK_ROW_OK=$BLOCK_ROW_OK BLOCK_BTN_OK=$BLOCK_BTN_OK DISABLE_ROW_OK=$DISABLE_ROW_OK DISABLE_BTN_OK=$DISABLE_BTN_OK"

    # ---------- 3. Block-install tap attempt: no detail ----------
    if scroll_until_visible revoke_store_block \
        "Revocation drill BLOCK" store_block; then
      BK=$(button_after revoke_store_block "Revocation drill BLOCK")
      log "block button for tap attempt: $BK"
      set -- $BK
      if [ "${1:-}" = "false" ] && [ "${3:-0}" -gt 0 ] 2>/dev/null; then
        tap_xy "$2" "$3"; sleep 2
        dump_ui revoke_block_tapped; shot revoke_block_tapped
        if ! dump_has revoke_block_tapped "^Cancel$|^\u53d6\u6d88$" && \
           dump_has revoke_block_tapped "Revocation drill BLOCK"; then
          BLOCK_TAP_OK=1
        fi
      fi
    fi
    log "BLOCK_TAP_OK=$BLOCK_TAP_OK"

    # ---------- 4. Warn install still works end to end ----------
    if scroll_until_visible revoke_store_warn \
        "Revocation drill WARN" store_warn; then
      WB=$(button_after revoke_store_warn "Revocation drill WARN")
      log "warn button for install: $WB"
      set -- $WB
      if [ "${1:-}" = "true" ] && [ "${3:-0}" -gt 0 ] 2>/dev/null; then
        tap_xy "$2" "$3"; sleep 2
        dump_ui revoke_warn_detail; shot revoke_warn_detail
        if visible_tap revoke_warn_detail "^Install$|^\u5b89\u88c5$"; then
          log "warn detail Install tapped (download starts)"
          local_i=0
          for local_i in $(seq 1 15); do
            sleep 2
            dump_ui revoke_warn_consent
            dump_has revoke_warn_consent "Install plugin" && break
          done
          shot revoke_warn_consent
          dump_ui revoke_warn_consent_install
          if visible_tap revoke_warn_consent_install "^Install$|^\u5b89\u88c5$"; then
            log "warn consent Install tapped"; sleep 4
            dump_ui revoke_warn_result
            if dump_has revoke_warn_result "^Installed\.|^\u5df2\u5b89\u88c5"; then
              WARN_INSTALL_OK=1
              shot revoke_warn_result
              visible_tap revoke_warn_result "^OK$" || true
              sleep 2
            fi
          fi
        fi
      fi
    fi
    log "WARN_INSTALL_OK=$WARN_INSTALL_OK"
    # Install success triggers refreshIndex -> applyRevocations
    # annotates the warn record; diag revoke line must advance.
    if wait_diag_re_gt "store: index revoke applied=" "$REVOKE_BASE" 30 revoke_applied; then
      DIAG_REVOKE_OK=1
    fi
    log "DIAG_REVOKE_OK=$DIAG_REVOKE_OK"

    # ---------- 5. Management page after sync ----------
    if tap_home_row "^Script plugins$|^\u811a\u672c\u63d2\u4ef6$" script_plugins_after; then
      sleep 2
      collect_scroll manage revoke_manage "$EV/revoke_manage_union.txt" 8
      union_has "$EV/revoke_manage_union.txt" "Revoked: REVOKED:SECURITY|\u5df2\u540a\u9500\uff1aREVOKED:SECURITY" 2>/dev/null && DISABLE_MANAGE_OK=1
      union_has "$EV/revoke_manage_union.txt" "Revoked: warn:QUALITY|\u5df2\u540a\u9500\uff1awarn:QUALITY" 2>/dev/null && WARN_MANAGE_OK=1
      # Switch states from any collect dump.
      for d in "$EV"/revoke_collect_manage_*.xml; do
        [ -f "$d" ] || continue
        b=$(basename "$d" .xml)
        swd=$(switch_after "$b" "com.lingxi.drill.disable")
        sww=$(switch_after "$b" "com.lingxi.drill.warn")
        log "manage switches ($b): disable=[$swd] warn=[$sww]"
        case "$swd" in "false false "*) DISABLE_MANAGE_OK=$((DISABLE_MANAGE_OK + 10)) ;; esac
        case "$sww" in "true true "*) WARN_MANAGE_OK=$((WARN_MANAGE_OK + 10)) ;; esac
      done
      # Manual re-open attempt on the locked switch.
      if scroll_until_visible revoke_manage_disable \
          "com.lingxi.drill.disable" manage_disable; then
        SWD=$(switch_after revoke_manage_disable "com.lingxi.drill.disable")
        log "disable switch before re-open attempt: $SWD"
        set -- $SWD
        if [ "${1:-}" = "false" ] && [ "${2:-}" = "false" ] && \
           [ "${4:-0}" -gt 0 ] 2>/dev/null; then
          tap_xy "$3" "$4"; sleep 2
          dump_ui revoke_manage_reopen; shot revoke_manage_reopen
          SWD2=$(switch_after revoke_manage_reopen "com.lingxi.drill.disable")
          log "disable switch after re-open attempt: $SWD2"
          case "$SWD2" in "false false "*) SWITCH_LOCK_OK=1 ;; esac
        fi
      fi
    fi
    # Normalize the +10 switch evidence into the row flags.
    [ "$DISABLE_MANAGE_OK" -ge 11 ] && DISABLE_MANAGE_OK=1 || DISABLE_MANAGE_OK=0
    [ "$WARN_MANAGE_OK" -ge 11 ] && WARN_MANAGE_OK=1 || WARN_MANAGE_OK=0
    log "DISABLE_MANAGE_OK=$DISABLE_MANAGE_OK WARN_MANAGE_OK=$WARN_MANAGE_OK SWITCH_LOCK_OK=$SWITCH_LOCK_OK"
  else
    # ---------- Recovery/steady phase (zero revocations) ----------
    if union_has "$EV/revoke_store_union.txt" "\u5feb\u6377\u77ed\u8bed" 2>/dev/null && \
       ! union_has "$EV/revoke_store_union.txt" "Revocation drill|Revoked" 2>/dev/null; then
      REC_STORE_OK=1
    fi
    for d in "$EV"/revoke_collect_store_*.xml; do
      [ -f "$d" ] || continue
      b=$(basename "$d" .xml)
      p=$(button_after "$b" "\u5feb\u6377\u77ed\u8bed")
      log "recovery phrases button ($b): [$p]"
      case "$p" in "true "*) REC_STORE_OK=$((REC_STORE_OK + 10)) ;; esac
    done
    [ "$REC_STORE_OK" -ge 11 ] && REC_STORE_OK=1 || REC_STORE_OK=0
    if tap_home_row "^Script plugins$|^\u811a\u672c\u63d2\u4ef6$" script_plugins_after; then
      sleep 2
      collect_scroll manage revoke_manage "$EV/revoke_manage_union.txt" 8
      if ! union_has "$EV/revoke_manage_union.txt" "Revoked:|\u5df2\u540a\u9500" 2>/dev/null; then
        REC_MANAGE_OK=1
      fi
      for d in "$EV"/revoke_collect_manage_*.xml; do
        [ -f "$d" ] || continue
        b=$(basename "$d" .xml)
        swd=$(switch_after "$b" "com.lingxi.drill.disable")
        log "recovery manage switch ($b): disable=[$swd]"
        case "$swd" in "true true "*) REC_MANAGE_OK=$((REC_MANAGE_OK + 10)) ;; esac
      done
      [ "$REC_MANAGE_OK" -ge 11 ] && REC_MANAGE_OK=1 || REC_MANAGE_OK=0
    fi
    log "REC_STORE_OK=$REC_STORE_OK REC_MANAGE_OK=$REC_MANAGE_OK"
  fi
fi

# run74: leave the settings root behind, not a plugin subpage,
# so a following check in the same run starts from home.
for _exit_i in 1 2 3; do
  dump_ui "revoke_exit_$_exit_i" || break
  if dump_has "revoke_exit_$_exit_i" "Import plugin package" || \
     dump_has "revoke_exit_$_exit_i" "Refresh index|\\u5237\\u65b0\\u7d22\\u5f15"; then
    back_guarded "revoke_exit_$_exit_i" || break
  else
    break
  fi
done
# run75: home keeps its mid-list scroll offset after Back, and
# check_store tap_settings_row only searches downward for the
# Virtual keyboard row above that offset, so its selftest row
# search ran to About and missed. Scroll home back to the top.
settings_scroll_to_top "$CX" "$SH" revoke_exit

# Diag privacy: plugin ids never enter store: diag lines.
PRIVACY_OK=1
STORE_LINES=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "store:" || true)
case "$STORE_LINES" in
  *com.lingxi.drill*|*com.lingxi.example*)
    PRIVACY_OK=0; log "privacy leak in store diag: plugin id present" ;;
esac
adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -E "store:" | tail -20 | \
  while IFS= read -r line; do log "REVOKE_DIAG $line"; done
adb shell rm -f /sdcard/Download/lingxi-drill-disable-1.0.0.zip >/dev/null 2>&1

log "REVOKE_FLAGS phase=$PHASE sentinel=$SENTINEL_OK import=$IMPORT_OK before_enabled=$BEFORE_OK store_seq=$STORE_SEQ_OK warn_row=$WARN_ROW_OK warn_button=$WARN_BTN_OK block_row=$BLOCK_ROW_OK block_button=$BLOCK_BTN_OK block_tap_no_detail=$BLOCK_TAP_OK disable_row=$DISABLE_ROW_OK disable_button=$DISABLE_BTN_OK warn_install=$WARN_INSTALL_OK warn_manage=$WARN_MANAGE_OK disable_manage=$DISABLE_MANAGE_OK switch_locked=$SWITCH_LOCK_OK diag_revoke=$DIAG_REVOKE_OK privacy=$PRIVACY_OK"
log "REVOKE_RECOVERY_FLAGS phase=$PHASE sentinel=$SENTINEL_OK import=$IMPORT_OK before_enabled=$BEFORE_OK store_seq=$STORE_SEQ_OK rec_store=$REC_STORE_OK rec_manage=$REC_MANAGE_OK privacy=$PRIVACY_OK"
VERDICT_DONE=1
if [ "$PHASE" = "drill" ] && [ "$SENTINEL_OK" = "1" ] && \
   [ "$IMPORT_OK" = "1" ] && [ "$BEFORE_OK" = "1" ] && \
   [ "$STORE_SEQ_OK" = "1" ] && [ "$WARN_ROW_OK" = "1" ] && \
   [ "$WARN_BTN_OK" = "1" ] && [ "$BLOCK_ROW_OK" = "1" ] && \
   [ "$BLOCK_BTN_OK" = "1" ] && [ "$BLOCK_TAP_OK" = "1" ] && \
   [ "$DISABLE_ROW_OK" = "1" ] && [ "$DISABLE_BTN_OK" = "1" ] && \
   [ "$WARN_INSTALL_OK" = "1" ] && [ "$WARN_MANAGE_OK" = "1" ] && \
   [ "$DISABLE_MANAGE_OK" = "1" ] && [ "$SWITCH_LOCK_OK" = "1" ] && \
   [ "$DIAG_REVOKE_OK" = "1" ] && [ "$PRIVACY_OK" = "1" ]; then
  log "VERDICT revoke: PASS (drill seq$LIVE_SEQ warn/block-install/disable end to end; adjudicator must eyeball revoke_*.png)"
elif [ "$PHASE" = "recovery" ] && [ "$SENTINEL_OK" = "1" ] && \
   [ "$IMPORT_OK" = "1" ] && [ "$BEFORE_OK" = "1" ] && \
   [ "$STORE_SEQ_OK" = "1" ] && [ "$REC_STORE_OK" = "1" ] && \
   [ "$REC_MANAGE_OK" = "1" ] && [ "$PRIVACY_OK" = "1" ]; then
  log "VERDICT revoke: PASS (recovery seq$LIVE_SEQ no lingering revocation; removal-transition not proven on fresh bench, see drill plan)"
else
  log "VERDICT revoke: FAIL (phase=$PHASE; see REVOKE_FLAGS and revoke_*.png)"
fi
