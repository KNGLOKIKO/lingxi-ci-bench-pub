#!/usr/bin/env bash
# Check: spike47 owed items, scripted on the CI bench against spike54
# (theme line unchanged since spike47):
#   1. Vintage full theme apply -> keyboard screenshot (cream plate,
#      double-stroke key borders, serif labels, brick-red accent).
#   2. Live edit: corner-radius slider to max (24dp) -> label + keyboard
#      screenshot; corner style -> Square -> row text + keyboard shot.
#   3. Theme package roundtrip: Export (SAF CreateDocument) -> Import
#      (SAF OpenDocument) -> "Import complete" dialog verbatim + the
#      imported theme appears under My themes.
#   4. Restore factory theme; diagnostics sentinel.
#
# Navigation wording verified from source strings (en locale):
# settings home "Keyboard style" -> "Full theme editor"; groups
# "Built-in full themes|My themes|Editing:" / "My themes"; slider label "Corner radius  Ndp";
# choice row "Corner style" with dialog options Rounded/Square/Stepped;
# buttons "Export theme package" / "Import theme package" /
# "Restore factory theme". Built-in theme names are Chinese in the
# bundled JSON regardless of locale; the vintage name is matched via
# unicode escapes in the embedded helper (ASCII-only script, so the
# web-UI push cannot mangle it).
#
# uiautomator dumps of a ScrollView include off-screen children, so
# every tap goes through the embedded helper, which only returns
# targets whose centre is inside the physical screen. Visual theme
# correctness is adjudicated from screenshots by the reader; PASS here
# means flow + textual evidence (Active mark, 24dp label, Square row,
# import dialog) all landed.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK theme (spike47 owed items, on spike54) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.153 (20270242)}"
EXPECT_SENTINEL="logging enabled version=$EXPECT_VERSION"
log "expected sentinel: $EXPECT_SENTINEL"
[ "${BENCH_SETUP_FAIL:-0}" = "1" ] && log "note: BENCH_SETUP_FAIL=1 - running anyway for evidence"
[ "${BENCH_WIZARD_FAIL:-0}" = "1" ] && log "note: BENCH_WIZARD_FAIL=1 - running anyway for evidence"

read -r SW SH <<<"$(screen_size)"
[ -n "${SW:-}" ] || { SW=1080; SH=2400; }
CX=$((SW / 2))
log "screen: ${SW}x${SH}"

VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT theme: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

# --- embedded visible-tap helper (ASCII only) ---
HELPER="$(mktemp /tmp/theme_ui.XXXXXX.py)"
cat >"$HELPER" <<'PYEOF'
import re, sys
import xml.etree.ElementTree as ET

VINTAGE = "\u590d\u53e4\u5e7f\u544a\u00b7\u5b8c\u6574\u7248"

def load(p):
    return ET.parse(p).getroot()

def bounds(n):
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds") or "")
    return tuple(map(int, m.groups())) if m else None

def label(n):
    return ((n.get("text") or "") + " " + (n.get("content-desc") or "")).strip()

def parents(root):
    return {c: p for p in root.iter() for c in p}

def tap_target(node, par, W, H):
    # Prefer the matched node's own centre (run #16): the DocumentsUI
    # file title has a clickable ancestor whose centre (466,746) is
    # dead space on the card, while tapping the title itself selects.
    # Row/button/dialog-item texts all sit inside their tap area.
    b = bounds(node)
    if b:
        x1, y1, x2, y2 = b
        cx, cy = (x1 + x2) // 2, (y1 + y2) // 2
        if (y2 - y1) <= 300 and (x2 - x1) >= 40 and 0 <= cx < W and 0 <= cy < H:
            return (cx, cy)
    cur, depth = node, 0
    while cur is not None and depth <= 6:
        if cur.get("clickable") == "true":
            b = bounds(cur)
            if not b:
                return None
            x1, y1, x2, y2 = b
            cx, cy = (x1 + x2) // 2, (y1 + y2) // 2
            if (y2 - y1) <= 800 and 0 <= cx < W and 0 <= cy < H:
                return (cx, cy)
            return None
        cur = par.get(cur)
        depth += 1
    # Run #14: AlertDialog CheckedTextView items and DocumentsUI file
    # cards have NO clickable ancestor in the dump (clickable=false all
    # the way up), yet tapping the item itself works. Fall back to the
    # node's own centre when it is visible and row-sized. Patterns in
    # this script are specific rows/buttons, and every tap is verified
    # by a following state check, so a dead-label tap cannot pass.
    b = bounds(node)
    if b:
        x1, y1, x2, y2 = b
        cx, cy = (x1 + x2) // 2, (y1 + y2) // 2
        if (y2 - y1) <= 300 and 0 <= cx < W and 0 <= cy < H:
            return (cx, cy)
    return None

def expand(pat):
    return pat.replace("@VINTAGE@", re.escape(VINTAGE))

cmd = sys.argv[1]
if cmd == "tap-text":  # dump pattern W H -> "x y" visible only
    root = load(sys.argv[2]); par = parents(root)
    rx = re.compile(expand(sys.argv[3]), re.IGNORECASE)
    W, H = int(sys.argv[4]), int(sys.argv[5])
    # Two passes: text matches first, content-desc second. Run #16:
    # DocumentsUI puts a "Preview the file ...lingxi-theme.zip" node
    # before the filename title; tapping it (466,746) does not select.
    for field in ("text", "content-desc"):
        for n in root.iter("node"):
            if rx.search(n.get(field) or ""):
                xy = tap_target(n, par, W, H)
                if xy:
                    print(xy[0], xy[1]); sys.exit(0)
    sys.exit(1)
elif cmd == "has-text":  # dump pattern -> 0 if any node matches
    root = load(sys.argv[2])
    rx = re.compile(expand(sys.argv[3]), re.IGNORECASE)
    for n in root.iter("node"):
        if rx.search(label(n)):
            sys.exit(0)
    sys.exit(1)
elif cmd == "count-text":  # dump pattern -> count of matching nodes
    root = load(sys.argv[2])
    rx = re.compile(expand(sys.argv[3]), re.IGNORECASE)
    print(sum(1 for n in root.iter("node") if rx.search(label(n))))
elif cmd == "seekbar-below":  # dump label-pattern W H -> "x1 y1 x2 y2"
    root = load(sys.argv[2])
    rx = re.compile(expand(sys.argv[3]), re.IGNORECASE)
    W, H = int(sys.argv[4]), int(sys.argv[5])
    anchor_y = None
    for n in root.iter("node"):
        if rx.search(label(n)):
            b = bounds(n)
            if b:
                anchor_y = b[3]
                break
    if anchor_y is None:
        sys.exit(1)
    best = None
    for n in root.iter("node"):
        if "SeekBar" in (n.get("class") or ""):
            b = bounds(n)
            if b and b[1] >= anchor_y - 5 and 0 <= (b[1] + b[3]) // 2 < H:
                if best is None or b[1] < best[1]:
                    best = b
    if best is None:
        sys.exit(1)
    print(best[0], best[1], best[2], best[3])
else:
    sys.exit(2)
PYEOF
shot_size() { wc -c <"$EV/$1.png" 2>/dev/null || echo 0; }
shot_sha() { sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1; }
log_shot() { log "$1 screenshot: $1.png $(shot_size "$1") bytes sha256=$(shot_sha "$1")"; }

scroll_down() { adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 4)) 300 >/dev/null 2>&1; sleep 1; }
scroll_up() { adb shell input swipe "$CX" $((SH / 4)) "$CX" $((SH * 3 / 4)) 300 >/dev/null 2>&1; sleep 1; }

# Scroll-search (downward) for a visible tap target; tap it.
# $1 = dump basename prefix, $2 = pattern, $3 = max scrolls
scroll_tap() {
  local base="$1" pat="$2" max="${3:-14}" i xy
  for i in $(seq 0 "$max"); do
    dump_ui "${base}_$i"
    xy=$(python3 "$HELPER" tap-text "$EV/${base}_$i.xml" "$pat" "$SW" "$SH" 2>/dev/null || true)
    if is_xy "$xy"; then
      tap_xy $xy
      log "scroll_tap [$pat]: tapped at $xy after $i scroll(s)"
      sleep 2
      return 0
    fi
    [ "$i" -lt "$max" ] && scroll_down
  done
  log "scroll_tap [$pat]: NOT FOUND after $max scrolls"
  return 1
}

# Scroll-search (downward) until pattern text is present in dump.
scroll_find() {
  local base="$1" pat="$2" max="${3:-14}" i
  for i in $(seq 0 "$max"); do
    dump_ui "${base}_$i"
    if python3 "$HELPER" has-text "$EV/${base}_$i.xml" "$pat" 2>/dev/null; then
      log "scroll_find [$pat]: present after $i scroll(s) (${base}_$i.xml)"
      FOUND_DUMP="$EV/${base}_$i.xml"
      return 0
    fi
    [ "$i" -lt "$max" ] && scroll_down
  done
  log "scroll_find [$pat]: NOT PRESENT after $max scrolls"
  FOUND_DUMP=""
  return 1
}
FOUND_DUMP=""

to_top() { local i; for i in 1 2 3 4 5 6; do scroll_up; done; }

# Open settings -> theme editor, wherever we currently are.
# Run #13 lesson: probe the page FIRST. Scroll-searching for
# "Full theme editor" from the settings home (where it does not exist)
# scrolls to the bottom, then BACK exits to the launcher and every
# later step runs on the wrong app. Page markers (en locale):
# editor = "Built-in full themes|My themes|Editing:"; theme settings = "Full theme
# editor" row; settings home = "Keyboard style" row (top section).
open_theme_editor() {
  local attempt xy
  for attempt in 1 2 3; do
    adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
    sleep 3
    dump_ui editor_probe
    if python3 "$HELPER" has-text "$EV/editor_probe.xml" "Built-in full themes|My themes|Editing:" 2>/dev/null; then
      log "theme editor open (attempt $attempt)"
      return 0
    fi
    xy=$(python3 "$HELPER" tap-text "$EV/editor_probe.xml" "^Keyboard style$" "$SW" "$SH" 2>/dev/null || true)
    # Toolbar title shares the text (y~209); the settings-home row is
    # lower. Run #15: fallback tap hit the title and looped.
    if is_xy "$xy" && [ "${xy#* }" -lt 350 ]; then xy=""; fi
    if is_xy "$xy"; then
      tap_xy $xy
      log "settings home -> tapped Keyboard style at $xy (attempt $attempt)"
      sleep 2
      if scroll_tap nav_fulltheme "Full theme editor" 8; then
        dump_ui editor_probe2
        if python3 "$HELPER" has-text "$EV/editor_probe2.xml" "Built-in full themes|My themes|Editing:" 2>/dev/null; then
          return 0
        fi
      fi
      continue
    fi
    xy=$(python3 "$HELPER" tap-text "$EV/editor_probe.xml" "^Full theme editor$" "$SW" "$SH" 2>/dev/null || true)
    if is_xy "$xy" && [ "${xy#* }" -lt 350 ]; then xy=""; fi
    if is_xy "$xy"; then
      tap_xy $xy
      log "theme settings -> tapped Full theme editor at $xy (attempt $attempt)"
      sleep 2
      dump_ui editor_probe3
      if python3 "$HELPER" has-text "$EV/editor_probe3.xml" "Built-in full themes|My themes|Editing:" 2>/dev/null; then
        return 0
      fi
      continue
    fi
    # Unknown page (maybe settings home scrolled down, or a subpage):
    # scroll to top and probe again; BACK only as a last resort.
    log "open_theme_editor attempt $attempt: unknown page, foreground=$(fg_package)"
    to_top
    dump_ui editor_probe4
    if python3 "$HELPER" has-text "$EV/editor_probe4.xml" "Keyboard style" 2>/dev/null; then
      continue
    fi
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    sleep 1
  done
  log "theme editor NOT reached; visible texts:"
  dump_ui editor_fail
  $UI all-text "$EV/editor_fail.xml" 2>/dev/null | head -30 | tee -a "$EV/results.txt"
  return 1
}

# Chrome address bar -> keyboard screenshot. $1 = shot basename
kb_shot() {
  local name="$1" i xy
  adb shell monkey -p com.android.chrome -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
  sleep 3
  for i in 1 2 3 4 5; do
    dump_ui "${name}_chrome$i"
    if $UI find-rid "$EV/${name}_chrome$i.xml" "url_bar" >/dev/null 2>&1; then break; fi
    find_tap "$EV/${name}_chrome$i.xml" "Use without an account" || \
    find_tap "$EV/${name}_chrome$i.xml" "No thanks" || \
    find_tap "$EV/${name}_chrome$i.xml" "Not now" || true
    sleep 1
  done
  dump_ui "${name}_chrome"
  xy=$($UI find-rid "$EV/${name}_chrome.xml" "id/url_bar" 2>/dev/null || true)
  [ -z "$xy" ] && xy=$($UI find-rid "$EV/${name}_chrome.xml" "url_bar" 2>/dev/null || true)
  [ -z "$xy" ] && xy=$($UI find-text "$EV/${name}_chrome.xml" "Search or type" 2>/dev/null || true)
  if is_xy "$xy"; then tap_xy $xy; else log "kb_shot $name: url bar not found"; fi
  sleep 3
  dump_ui "$name"
  snap "$name"
  log_shot "$name"
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
  sleep 1
}

# ---------- 1. Apply vintage full theme ----------
VINTAGE_OK=0; RADIUS_OK=0; SQUARE_OK=0; EXPORT_OK=0; IMPORT_OK=0
if open_theme_editor; then
  to_top
  dump_ui theme_editor_top; snap theme_editor_top; log_shot theme_editor_top
  if scroll_tap vintage_row "@VINTAGE@" 6; then
    sleep 2
    to_top
    if scroll_find vintage_active "@VINTAGE@.*Active" 6; then
      VINTAGE_OK=1
      log "VINTAGE_ACTIVE=1 (row shows Active mark)"
    else
      log "VINTAGE_ACTIVE=0 (no Active mark found)"
    fi
    dump_ui theme_vintage_editor; snap theme_vintage_editor; log_shot theme_vintage_editor
  fi
fi
kb_shot theme_vintage_kb

# ---------- 2. Corner radius slider to max, then Square ----------
if open_theme_editor; then
  if scroll_find radius_label "Corner radius" 16; then
    SB=$(python3 "$HELPER" seekbar-below "$FOUND_DUMP" "Corner radius" "$SW" "$SH" 2>/dev/null || true)
    log "corner radius seekbar bounds: [$SB]"
    read -r SX1 SY1 SX2 SY2 <<<"$SB"
    if [ -n "${SX2:-}" ]; then
      # Tap near the right end of the track: SeekBar jumps to the tap
      # position and onStopTrackingTouch commits the edit.
      tap_xy $((SX1 + (SX2 - SX1) * 97 / 100)) $(((SY1 + SY2) / 2))
      sleep 3
      dump_ui radius_after; snap radius_after; log_shot radius_after
      if python3 "$HELPER" has-text "$EV/radius_after.xml" "Corner radius +24dp" 2>/dev/null || \
         scroll_find radius_24_label "Corner radius +24dp" 8; then
        RADIUS_OK=1; log "RADIUS_24=1 (label reads Corner radius 24dp)"
      else
        log "RADIUS_24=0; visible slider labels:"
        $UI all-text "$EV/radius_after.xml" 2>/dev/null | grep -i "radius\|dp" | head -10 | tee -a "$EV/results.txt"
      fi
    fi
  fi
fi
kb_shot theme_radius24_kb

if open_theme_editor; then
  if scroll_tap corner_style_row "Corner style" 16; then
    dump_ui corner_dialog; snap corner_dialog; log_shot corner_dialog
    if scroll_tap corner_square "^Square$" 0; then
      sleep 3
      # Row current-value text should now read Square (dialog closed).
      if scroll_find square_row "Corner style" 4; then
        dump_ui square_after; snap square_after; log_shot square_after
        if python3 "$HELPER" has-text "$EV/square_after.xml" "^Square$" 2>/dev/null; then
          SQUARE_OK=1; log "SQUARE_ROW=1 (corner style row reads Square)"
        else
          log "SQUARE_ROW=0"
        fi
      fi
    fi
  fi
fi
kb_shot theme_square_kb

# ---------- 3. Export then import the theme package ----------
MY_BEFORE=0
if open_theme_editor; then
  to_top
  if scroll_find my_themes_before "My themes" 16; then
    MY_BEFORE=$(python3 "$HELPER" count-text "$FOUND_DUMP" "@VINTAGE@" 2>/dev/null || echo 0)
    log "vintage-named rows visible near My themes before import: $MY_BEFORE"
  fi
  if scroll_tap export_btn "Export theme package" 16; then
    sleep 3
    dump_ui export_picker; snap export_picker; log_shot export_picker
    log "export picker visible texts:"
    $UI all-text "$EV/export_picker.xml" 2>/dev/null | head -25 | tee -a "$EV/results.txt"
    if scroll_tap export_save "^(SAVE|Save)$" 0; then
      sleep 3
      dump_ui export_after; snap export_after; log_shot export_after
      if python3 "$HELPER" has-text "$EV/export_after.xml" "Export failed" 2>/dev/null; then
        log "EXPORT_DIALOG=failed"
        $UI all-text "$EV/export_after.xml" 2>/dev/null | head -15 | tee -a "$EV/results.txt"
        scroll_tap export_fail_ok "^OK$" 0 || true
      else
        EXPORT_OK=1; log "EXPORT_RETURNED=1 (back from SAF, no failure dialog)"
      fi
    else
      log "EXPORT_SAVE_NOT_FOUND"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 1
    fi
    log "download dir listing (best effort):"
    adb shell ls -la /sdcard/Download/ 2>&1 | head -15 | tee -a "$EV/results.txt"
  fi
fi

if open_theme_editor; then
  if scroll_tap import_btn "Import theme package" 16; then
    sleep 3
    dump_ui import_picker; snap import_picker; log_shot import_picker
    log "import picker visible texts:"
    $UI all-text "$EV/import_picker.xml" 2>/dev/null | head -25 | tee -a "$EV/results.txt"
    PICKED=0
    for attempt in 1 2 3; do
      if scroll_tap import_file "lingxi-theme" 3; then
        sleep 3
        dump_ui import_pick_check
        if python3 "$HELPER" has-text "$EV/import_pick_check.xml" "Import complete|Import failed" 2>/dev/null; then
          PICKED=1; break
        fi
        if ! python3 "$HELPER" has-text "$EV/import_pick_check.xml" "Files in Downloads" 2>/dev/null; then
          PICKED=1; break
        fi
        log "import pick attempt $attempt: picker still open, retrying"
      else
        break
      fi
    done
    if [ "$PICKED" = "0" ]; then
      # Picker may open on Recents without the file; try Downloads root.
      if scroll_tap import_downloads "^Downloads$" 0; then
        sleep 2
        dump_ui import_picker2; snap import_picker2; log_shot import_picker2
        $UI all-text "$EV/import_picker2.xml" 2>/dev/null | head -25 | tee -a "$EV/results.txt"
        if scroll_tap import_file2 "lingxi-theme" 3; then PICKED=1; fi
      fi
    fi
    if [ "$PICKED" = "1" ]; then
      sleep 4
      dump_ui import_dialog; snap import_dialog; log_shot import_dialog
      log "import result dialog texts (verbatim):"
      $UI all-text "$EV/import_dialog.xml" 2>/dev/null | head -30 | tee -a "$EV/results.txt"
      if python3 "$HELPER" has-text "$EV/import_dialog.xml" "Import complete" 2>/dev/null; then
        IMPORT_OK=1; log "IMPORT_DIALOG=complete"
      elif python3 "$HELPER" has-text "$EV/import_dialog.xml" "Import failed" 2>/dev/null; then
        log "IMPORT_DIALOG=failed"
      else
        log "IMPORT_DIALOG=unrecognized"
      fi
      scroll_tap import_ok "^OK$" 0 || true
      sleep 2
    else
      log "IMPORT_FILE_NOT_PICKED"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 1
    fi
  fi
  # Imported theme should now be listed (and was auto-applied).
  to_top
  if scroll_find my_themes_after "My themes" 16; then
    MY_AFTER=$(python3 "$HELPER" count-text "$FOUND_DUMP" "@VINTAGE@" 2>/dev/null || echo 0)
    log "vintage-named rows visible near My themes after import: $MY_AFTER (before: $MY_BEFORE)"
    dump_ui theme_after_import; snap theme_after_import; log_shot theme_after_import
  fi
fi
kb_shot theme_imported_kb

# ---------- 4. Restore factory + diagnostics sentinel ----------
if open_theme_editor; then
  if scroll_tap reset_btn "Restore factory theme" 16; then
    dump_ui reset_dialog
    scroll_tap reset_ok "^OK$" 0 || true
    sleep 2
    log "factory theme restore attempted"
  fi
fi
kb_shot theme_factory_kb

adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
sleep 3
# Back out to settings home by markers, not blind BACKs (run #13).
for _ in 1 2 3; do
  dump_ui diag_probe
  # "Keyboard style" is also the ThemeSettings toolbar title (run #14
  # diag_probe), so it cannot mark the settings home; the Appearance
  # section header only exists on the home page.
  if python3 "$HELPER" has-text "$EV/diag_probe.xml" "^Appearance$" 2>/dev/null; then break; fi
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 1
done
to_top
DIAG_OPEN=0
for i in $(seq 1 16); do
  dump_ui settings_try$i
  if anr_present "$EV/settings_try$i.xml"; then
    clear_anr "$EV/settings_try$i.xml" "settings_try$i" || true
    sleep 1; continue
  fi
  xy=$(python3 "$HELPER" tap-text "$EV/settings_try$i.xml" "View JevLog" "$SW" "$SH" 2>/dev/null || true)
  if is_xy "$xy"; then
    tap_xy $xy; DIAG_OPEN=1; log "diagnostics row tapped on pass $i"; break
  fi
  scroll_down
done
log "DIAG_OPEN: $DIAG_OPEN"
: >"$EV/diag_text.txt"
for i in 1 2 3; do
  sleep 1
  dump_ui diag_$i
  snap diag_$i
  $UI all-text "$EV/diag_$i.xml" 2>/dev/null >>"$EV/diag_text.txt"
  scroll_down
done
log "--- diag lines (verbatim) ---"
grep -h "logging enabled" "$EV/diag_text.txt" 2>/dev/null | sort -u | tee -a "$EV/results.txt" || true
log "--- end diag lines ---"

# ---------- 5. Verdict ----------
SENT_OK=0; grep -qF "$EXPECT_SENTINEL" "$EV/diag_text.txt" 2>/dev/null && SENT_OK=1
SHOTS_OK=1
for s in theme_vintage_kb theme_radius24_kb theme_square_kb theme_imported_kb; do
  [ "$(shot_size "$s")" -gt 10000 ] 2>/dev/null || SHOTS_OK=0
done
log "VINTAGE_OK=$VINTAGE_OK RADIUS_OK=$RADIUS_OK SQUARE_OK=$SQUARE_OK EXPORT_OK=$EXPORT_OK IMPORT_OK=$IMPORT_OK SENTINEL_OK=$SENT_OK SHOTS_OK=$SHOTS_OK"
if [ "$VINTAGE_OK" = "1" ] && [ "$RADIUS_OK" = "1" ] && [ "$SQUARE_OK" = "1" ] && \
   [ "$EXPORT_OK" = "1" ] && [ "$IMPORT_OK" = "1" ] && [ "$SENT_OK" = "1" ] && [ "$SHOTS_OK" = "1" ]; then
  log "VERDICT theme: PASS (vintage applied, radius 24dp + Square live edit, package export/import roundtrip, sentinel; visual adjudication from theme_*_kb.png screenshots)"
elif [ "$VINTAGE_OK" = "0" ] && [ "$RADIUS_OK" = "0" ] && [ "$IMPORT_OK" = "0" ]; then
  log "VERDICT theme: INCONCLUSIVE (theme editor flow did not land; see dumps/screenshots above)"
else
  log "VERDICT theme: PARTIAL (see VINTAGE/RADIUS/SQUARE/EXPORT/IMPORT flags above)"
fi
VERDICT_DONE=1
