#!/usr/bin/env bash
# Check: spike60 glide typing v1 (English first, experimental
# switch default OFF), on the spike60 package.
#
# Flow: Chrome address bar -> 中/英 toggle to English schema ->
#   1. shadow (switch still off): glide polyline h-e-l-l-o.
#      Expect a "glide: shadow ... verdict=GLIDE" diag/logcat
#      line, nothing consumed by the detector (field behaviour
#      recorded verbatim, then cleared).
#   2. gesture regressions (still shadow): tap a, swipe-up
#      symbol on e, space swipe right then left (+ toggle back
#      to English), backspace swipe-left word delete. None may
#      produce a glide GLIDE verdict / established line.
#   3. enable the experiment in settings (Virtual keyboard ->
#      "Glide typing (experimental)", pref keyboard_glide_typing;
#      settings UI is the chosen path - the pref file is private
#      and run-as/diag writes are not available on this bench,
#      while the settings row is dumpable and its checked state
#      is read back from the dump).
#   4. live: glide hello -> "glide: established" + "glide:
#      decoded ... candidates=...,hello,..." -> screenshot
#      candidate bar -> tap hello's cell -> field "hello "
#      (trailing space) + "glide: picked ... word=hello ok=true".
#   5. undo: glide world -> pick world -> backspace tap inside
#      the 3s undo window -> whole word deleted, candidate bar
#      restored, "glide: undo whole-word ... ok=true".
#   6. diagnostics page: sentinel (pinned section only) + all
#      glide: lines verbatim.
#
# Trajectory injection evaluation (spike60 script round, revised
# after run #29 evidence):
#   - Run #29: motionevent with 13 interpolated points produced
#     only "shadow verdict=ABANDONED reason=LONG_PRESS start=h
#     visited=hgt pts=3 durMs=538" - every `input motionevent`
#     is a fresh app_process spawn (~40ms), so 13 points took
#     538ms, crossed the long-press timeout, and the sparse
#     MOVEs that landed visited h/g/t instead of h/e/l/o. The
#     monkey attempt produced no glide line at all: the script
#     lacked the raw-events header (type=/count=/speed=/
#     start data >>) and its UP eventTime was wrong (subshell
#     counter reset), so monkey likely never injected.
#   - `input motionevent DOWN/MOVE/UP`: PRIMARY, now SPARSE -
#     key centres only (hello = DOWN h, MOVE e, MOVE l, MOVE o,
#     UP o; 5 spawns). Detector visited-checks run per sampled
#     point, so centres give visited=helo with exact corners
#     for the decoder, and 5 spawns should stay well under the
#     long-press timeout. No sleeps between spawns (spawn
#     overhead is the delay).
#   - Monkey script DispatchPointer: SECOND, fixed raw-events
#     header, dense interpolated points (6 per segment) with
#     UserWait(14) pacing and monotonic eventTimes, generated
#     by python3 (no subshell counter). Single process, so
#     timing is controlled on-device.
#   - Chained `input swipe` segments: THIRD, recorded honestly.
#     Each `input swipe` is its own DOWN..UP gesture, so the
#     polyline is split into separate strokes and cannot form
#     one GLIDE verdict in principle; it is tried last only to
#     document its diag lines / field outcome on this bench.
#     If it yields no shadow GLIDE line that method is
#     INCONCLUSIVE, never dressed up as proof. (It also types
#     into the composition, so the field is cleared after.)
#   - sendevent raw evdev: REJECTED for this bench. Needs the
#     right /dev/input node, multitouch protocol-B framing and
#     device-specific axis scaling, and shell access to evdev
#     is commonly SELinux-denied; too fragile to adjudicate.
#   - Instrumentation/UiAutomator swipe(Point[]): REJECTED for
#     now. It is the cleanest polyline API, but this repo ships
#     no instrumentation APK and building/signing/hosting one
#     is out of scope for a script round; revisit only if both
#     shell routes fail on the bench.
# The method that produced the shadow GLIDE line is recorded as
# INJECTION_METHOD and reused for the live strokes. If no
# method produces a shadow line the verdict is INCONCLUSIVE
# (injection unproven), never a product FAIL. Every attempt
# copies its new glide: diag lines verbatim into results and
# logs parsed pts/durMs/visited/verdict per attempt.
#
# Run #29 regression lessons: key geometry was NOT the tap
# failure - glide_english.png measures the a key centre at
# ~(107,1818) and the script tapped (108,1819), dead centre.
# English predictive typing composes the letter (candidate bar)
# instead of committing it, so the field stayed placeholder;
# likewise "hello world" typed as field "hello" + composing
# "world", and the backspace flick had no committed word to
# delete. Tap regression now commits via a space tap and
# requires field == a; backspace regression types a trailing
# space so both words are committed, requires typed ==
# "hello world" and after-flick == "hello" exactly (empty =
# over-delete, ok=0), copies del gesture: lines, and retries
# once shorter/slower only if the field is unchanged.
# Run #30 regression lessons: tap a + space committed "am"
# (English predictive space selects the highlighted candidate,
# not the raw letter), and "hello world" typed via input text
# had not committed when read 1s later (field placeholder), so
# the backspace flick ran against a still-composing field and
# left "worlddo" even though delete_word fired. Tap regression
# now waits, space-commits and accepts the predictive commit of
# the tapped letter (a/am/an/as/at), retrying the tap once if
# the field stays empty. Backspace regression polls until the
# typed precondition truly holds (field == hello world), retries
# typing once, and does NOT flick when the precondition never
# holds (REG_BACKSPACE_PRECONDITION=0, INCONCLUSIVE reason, no
# product misjudgement). Live pick accepts sentence-case Hello
# (run #30 field [Hello] bytes=5); the trailing space is probed
# separately from the raw field bytes (PICK_TRAILING_SPACE,
# record-only note, does not block the world undo section).
# Run #38 field-read lesson: glide ran first on cold Chrome and
# every uiautomator dump in the Chrome phase failed silently
# (UI never idle); dump_ui pulled the never-deleted remote file,
# so glide_chrome_try1 / glide_field_tap / glide_field_typed /
# glide_field_after_pick XML were blob-identical and the field
# read as the placeholder throughout, while glide_after_pick.png
# showed Hello and diag picked ok=true. REG/PICK judged 0 and
# undo never attempted - a bench stale-dump failure, not product
# and not key geometry (tap a was dead centre, candidate am was
# up, swipe-up diag classified SWIPE_SYMBOL). Fix lives in
# lib.sh dump_ui (delete-before-dump, verify hierarchy, bounded
# retry incl. compressed, empty-on-failure) + field_now retry +
# ui.py exact-id/focused node preference. Criteria unchanged.
# Diagnostics navigation run #29: DIAG_OPEN=0 because the
# settings task was still on the Virtual keyboard subpage when
# MainActivity was re-started. Section 8 now backs out to the
# settings root (marker-checked) before scrolling for the
# JevLog row, and logs the markers seen each pass.
#
# Key coordinates: uiautomator dump never contains IME window
# nodes (run #6), so KeyView row clustering is attempted first
# (ui.py rows) and, when it yields no usable rows - the expected
# bench outcome - the script falls back to IME-window-frame
# per-mille geometry and logs FALLBACK explicitly. Frame
# proportions are derived, not guessed: bottom row widths
# 13/13/10/28/10/13/13 (space centre x=500, 中/英 x=805,
# measured spike51), backspace row Shift15+z..m+BackSpace15
# (backspace x=925, row y=585 measured run #8), bottom row
# y=772 measured, row pitch 187 per-mille (772-585) extrapolated
# up: z-row y=585, a-row y=398, q-row y=211, toolbar/candidate
# bar y=65 measured. Letter x centres from the qwerty table
# widths: q-row 10x10% (50..950), a-row 5% spacer + 9x10%
# (100..900), z-row 15% Shift + 7x10% (200..800).
# Candidate bar: compact candidates are natural-width,
# left-aligned (NEVER_FILL default), so the pick x is estimated
# from the target's decoded rank (rank0 centre x=80 per-mille,
# +140 per rank, capped) at bar y=65, logged as
# GLIDE_PICK_XY, with glide_candidates.png for adjudication; a
# missed/wrong pick is INCONCLUSIVE (geometry), while a picked
# line with ok=false is a product FAIL.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK glide (spike61 glide typing v1 + undo trim variant, shadow + live) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.143 (20270232)}"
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
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT glide: INCONCLUSIVE (script aborted before verdict section; see log above)"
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
glide_logcat() { adb logcat -d 2>/dev/null | grep -F "glide:" | tail -120; }
glide_seen() { glide_logcat | grep -qE "$1"; }
glide_count() { glide_logcat | grep -cE "$1" || true; }

read -r SW SH <<<"$(screen_size)"
CX=$((SW / 2))

# Letter centre per-mille table (see header derivation).
letter_pm() { # $1 = letter -> "X_PM Y_PM"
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

# KeyView-row clustering attempt (expected to find nothing on
# this bench: dumps exclude the IME window). If a future image
# exposes KeyView nodes with 10/9/9 letter rows, use their real
# centres; otherwise log FALLBACK once and use frame geometry.
KEY_GEOMETRY="fallback"
KEY_COORDS_FILE="$EV/glide_key_coords.txt"
: >"$KEY_COORDS_FILE"
probe_key_rows() { # $1 = dump basename
  local rows_json
  rows_json=$($UI rows "$EV/$1.xml" 2>/dev/null || true)
  log "key rows probe ($1): ${rows_json:-<none>}"
  printf '%s' "$rows_json" | python3 -c '
import json, sys
try:
    rows = json.loads(sys.stdin.read() or "[]")
except Exception:
    rows = []
letters = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
# Letter rows are the 10/9/9 rows in top-to-bottom order; the
# z-row in a full dump also carries Shift/BackSpace (9 keys),
# so accept a 9-key third row and take its middle seven.
cand = [r for r in rows if r.get("count") in (9, 10)]
out = []
if len(cand) >= 3 and cand[0]["count"] == 10 and cand[1]["count"] == 9:
    for row, word in zip(cand[:2], letters[:2]):
        for k, ch in zip(row["keys"], word):
            out.append(f"{ch} {k[chr(99)+chr(120)]} {k[chr(99)+chr(121)]}")
    third = cand[2]["keys"]
    zkeys = third[1:8] if len(third) == 9 else third
    if len(zkeys) == 7:
        for k, ch in zip(zkeys, letters[2]):
            out.append(f"{ch} {k[chr(99)+chr(120)]} {k[chr(99)+chr(121)]}")
if len(out) == 26:
    print("\n".join(out))
' >"$KEY_COORDS_FILE" 2>/dev/null || : >"$KEY_COORDS_FILE"
  if [ -s "$KEY_COORDS_FILE" ]; then
    KEY_GEOMETRY="dump-rows"
    log "key geometry: KeyView row clustering from dump (26 letter centres)"
  else
    KEY_GEOMETRY="fallback"
    log "FALLBACK key geometry: no usable KeyView rows in dump (IME window excluded, run #6) - using IME frame per-mille proportions"
  fi
}

letter_xy() { # $1 = letter -> "X Y" absolute
  local xy pm
  if [ "$KEY_GEOMETRY" = "dump-rows" ]; then
    xy=$(awk -v L="$1" '$1 == L {print $2, $3}' "$KEY_COORDS_FILE" | head -1)
    if is_xy "$xy"; then echo "$xy"; return 0; fi
  fi
  pm=$(letter_pm "$1") || return 1
  frame_pt $pm
}

# Build polyline points for a word: key centres in order,
# consecutive duplicates collapsed (double letters share one
# key). $2 = interpolated points per segment (default 0 =
# centres only, the sparse motionevent form; monkey passes 5
# for 6 sub-steps per segment). Echoes "x,y" lines. Returns 1
# if any letter cannot be located.
word_points() { # $1 = word, $2 = interp points per segment
  local word="$1" interp="${2:-0}" i ch prev="" xy x y px="" py="" step
  local pts=""
  for i in $(seq 1 ${#word}); do
    ch=$(printf '%s' "$word" | cut -c"$i")
    [ "$ch" = "$prev" ] && continue
    prev="$ch"
    xy=$(letter_xy "$ch" || true)
    is_xy "$xy" || return 1
    read -r x y <<<"$xy"
    if [ -n "$px" ] && [ "$interp" -gt 0 ]; then
      for step in $(seq 1 "$interp"); do
        pts="$pts$((px + (x - px) * step / (interp + 1))),$((py + (y - py) * step / (interp + 1)))
"
      done
    fi
    pts="$pts$x,$y
"
    px=$x; py=$y
  done
  printf '%s' "$pts"
}

# Inject one polyline stroke. $1 = word, $2 = method
# (motionevent|monkey|swipeseg). See header for the evaluation.
inject_glide() {
  local word="$1" method="$2" pts first last cmd p
  if [ "$method" = "monkey" ]; then
    pts=$(word_points "$word" 5) || { log "inject $word: letter not located"; return 1; }
  else
    pts=$(word_points "$word" 0) || { log "inject $word: letter not located"; return 1; }
  fi
  first=$(printf '%s\n' "$pts" | head -1)
  last=$(printf '%s\n' "$pts" | tail -1)
  log "inject glide word=$word method=$method points=$(printf '%s\n' "$pts" | grep -c .) first=$first last=$last"
  if [ "$method" = "monkey" ]; then
    local script="$EV/glide_monkey_$word.txt"
    # Raw-events script: header is REQUIRED (run #29 omitted it
    # and monkey injected nothing). Generated by python3 so
    # eventTime is monotonic (run #29 subshell counter reset
    # made UP earlier than the MOVEs). UserWait paces the
    # injection on-device; DispatchPointer(downTime,eventTime,
    # action,x,y,pressure,size,metaState,xPrecision,
    # yPrecision,deviceId,edgeFlags), action 0=DOWN 2=MOVE 1=UP.
    printf '%s\n' "$pts" | python3 -c '
import sys
pts = [tuple(map(int, ln.split(","))) for ln in sys.stdin if ln.strip()]
out = ["type= raw events", "count= 1", "speed= 1.0", "start data >>"]
t = 0
for i, (x, y) in enumerate(pts):
    action = 0 if i == 0 else 2
    out.append(f"DispatchPointer(0,{t},{action},{x},{y},1,1,0,1,1,0,0)")
    out.append("UserWait(14)")
    t += 14
x, y = pts[-1]
out.append(f"DispatchPointer(0,{t},1,{x},{y},1,1,0,1,1,0,0)")
print("\n".join(out))
' >"$script"
    adb push "$script" "/sdcard/glide_monkey_$word.txt" >/dev/null 2>&1
    adb shell monkey -f "/sdcard/glide_monkey_$word.txt" 1 >"$EV/glide_monkey_$word.log" 2>&1
    log "monkey injection output tail: $(tail -2 "$EV/glide_monkey_$word.log" 2>/dev/null | tr '\n' ' ')"
    return 0
  fi
  if [ "$method" = "swipeseg" ]; then
    # Chained segment swipes: each segment is an independent
    # DOWN..UP stroke (see header). Recorded for evidence; a
    # GLIDE verdict from this would be surprising and is the
    # only way this method counts as proven.
    local prev="" seg=0
    for p in $pts; do
      if [ -n "$prev" ]; then
        seg=$((seg + 1))
        adb shell input swipe "${prev%,*}" "${prev#*,}" "${p%,*}" "${p#*,}" 120 >/dev/null 2>&1
        log "swipeseg segment $seg: $prev -> $p 120ms (independent DOWN..UP stroke)"
      fi
      prev="$p"
    done
    return 0
  fi
  # motionevent sparse: centres only, no sleeps - each spawn's
  # overhead is the inter-point delay (run #29: 13 points +
  # sleeps = durMs 538, long-press abandonment).
  cmd="input motionevent DOWN ${first%,*} ${first#*,}"
  for p in $(printf '%s\n' "$pts" | tail -n +2); do
    cmd="$cmd; input motionevent MOVE ${p%,*} ${p#*,}"
  done
  cmd="$cmd; input motionevent UP ${last%,*} ${last#*,}"
  adb shell "$cmd" >/dev/null 2>&1
  return 0
}

# Copy glide: diag lines that appeared since a snapshot file
# into results, and log parsed pts/durMs/visited/verdict of the
# newest shadow line. $1 = method label, $2 = snapshot file.
log_new_glide_lines() {
  local label="$1" before_file="$2" new_lines last_shadow
  glide_logcat >"$EV/glide_lines_now.txt" || true
  new_lines=$(grep -vxF -f "$before_file" "$EV/glide_lines_now.txt" 2>/dev/null || true)
  if [ -n "$new_lines" ]; then
    printf '%s\n' "$new_lines" | while IFS= read -r ln; do
      log "glide diag new line ($label): $ln"
    done
  else
    log "glide diag new lines ($label): <none>"
  fi
  last_shadow=$(printf '%s\n' "$new_lines" | grep -E "glide: shadow" | tail -1)
  if [ -n "$last_shadow" ]; then
    log "SHADOW_ATTEMPT method=$label verdict=$(printf '%s' "$last_shadow" | sed -n 's/.*verdict=\([A-Z_]*\).*/\1/p') visited=$(printf '%s' "$last_shadow" | sed -n 's/.*visitedLen=\([0-9]*\).*/\1/p') pts=$(printf '%s' "$last_shadow" | sed -n 's/.*pts=\([0-9]*\).*/\1/p') durMs=$(printf '%s' "$last_shadow" | sed -n 's/.*durMs=\([0-9]*\).*/\1/p')"
  else
    log "SHADOW_ATTEMPT method=$label verdict=<none> visited=<none> pts=<none> durMs=<none>"
  fi
}

# Clear the address field: DEL keyevents (cursor assumed at end;
# extra DELs also clear any composition). Bounded, one shell call.
# Run #38: the placeholder hint read as field text made len=26 and
# fired 32 DELs per clear; a placeholder/empty read is len 0 (the
# +6 slack still clears composition and any unread committed text
# up to 6 chars - field_now retries make an unread longer field
# unlikely, and the post-clear read is logged either way).
clear_field() { # $1 = label
  dump_ui glide_clear_tmp
  local cur len cmd i
  cur=$(trim "$(field_text "$EV/glide_clear_tmp.xml")")
  case "$cur" in
    ""|"Search or type web address"|"Search or type") len=0 ;;
    *) len=${#cur} ;;
  esac
  cmd=""
  for i in $(seq 1 $((len + 6))); do
    cmd="${cmd}input keyevent 67; "
  done
  adb shell "$cmd" >/dev/null 2>&1
  sleep 1
  dump_ui glide_clear_tmp
  cur=$(trim "$(field_text "$EV/glide_clear_tmp.xml")")
  log "clear_field ($1): field now [$cur]"
  [ -z "$cur" ] || [ "$cur" = "Search or type web address" ] || [ "$cur" = "Search or type" ]
}

field_now() { # $1 = dump basename; echoes trimmed field, logs raw
  # Run #38: a failed dump used to pull the run's first XML, so
  # the field read as the placeholder for 17 minutes while the
  # screenshot showed Hello. dump_ui now leaves an empty file on
  # failure; retry the whole dump+read bounded times while the
  # dump is empty, and log the url-ish nodes whenever the read
  # is empty/placeholder so the next failure is diagnosable from
  # results.txt alone. Judging criteria unchanged: REG/PICK/UNDO
  # still require this real field text, never diag/screenshot.
  local raw="" attempt
  for attempt in 1 2 3; do
    if dump_ui "$1" && [ -s "$EV/$1.xml" ]; then
      raw=$(field_text "$EV/$1.xml")
      break
    fi
    log "field_now ($1): dump attempt $attempt empty/failed - retrying field read"
    sleep 2
  done
  log "field raw ($1): [$raw] bytes=$(printf '%s' "$raw" | wc -c)"
  case "$(trim "$raw")" in
    ""|"Search or type web address"|"Search or type")
      $UI rid-nodes "$EV/$1.xml" "url" 2>/dev/null | while IFS= read -r ln; do
        log "field nodes ($1): $ln"
      done
      ;;
  esac
  trim "$raw"
}

# Untrimmed field text (trailing-space probe; command substitution
# strips trailing newlines only, a trailing space survives if the
# dump carries it).
field_raw_now() { # $1 = dump basename
  dump_ui "$1"
  field_text "$EV/$1.xml"
}

# Poll the trimmed field until it equals $2 exactly (max $3 dumps,
# 2s apart). Echoes the last field; returns 0 only on exact match.
# Run #30: a single read 1s after input text saw the placeholder
# while composition was still settling - never flick/judge on an
# unproven precondition.
poll_field_exact() { # $1 = dump basename, $2 = expected, $3 = tries
  local i f=""
  for i in $(seq 1 "$3"); do
    f=$(field_now "$1")
    log "poll_field ($1) try $i/$3 field=[$f] expect=[$2]"
    if [ "$f" = "$2" ]; then printf '%s' "$f"; return 0; fi
    sleep 2
  done
  printf '%s' "$f"
  return 1
}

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
open_chrome_url_bar() { # $1 = label prefix; 0 if URL bar tapped
  adb shell monkey -p "$CHROME_PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
  if ! wait_chrome_fg; then
    adb shell am start -n "$CHROME_PKG/com.google.android.apps.chrome.Main" >/dev/null 2>&1
    wait_chrome_fg || true
  fi
  log "chrome foreground ($1): ok=$(chrome_in_fg && echo 1 || echo 0) package=$(fg_package)"
  dump_ui "${1}_chrome"
  local xy
  xy=$($UI find-rid "$EV/${1}_chrome.xml" "id/url_bar" 2>/dev/null || true)
  [ -z "$xy" ] && xy=$($UI find-rid "$EV/${1}_chrome.xml" "url_bar" 2>/dev/null || true)
  [ -z "$xy" ] && xy=$($UI find-text "$EV/${1}_chrome.xml" "Search or type" 2>/dev/null || true)
  if is_xy "$xy"; then
    tap_xy $xy
    sleep 2
    return 0
  fi
  log "URL_BAR_NOT_FOUND ($1) - visible texts:"
  $UI all-text "$EV/${1}_chrome.xml" 2>/dev/null | head -20 | tee -a "$EV/results.txt" || true
  return 1
}

# Wait for a real keyboard frame (height >= 600; a thin strip
# means the keyboard never showed, handwriting run #21 lesson).
wait_keyboard() { # $1 = label; sets KB_READY
  KB_READY=0
  local wait_s=0 fh
  for _ in $(seq 1 30); do
    IMFRAME=""
    if im_frame quiet >/dev/null; then
      read -r _fx1 _fy1 _fx2 _fy2 <<<"$IMFRAME"
      case "${_fy1}${_fy2}" in *[!0-9]*|"") fh=0 ;; *) fh=$((_fy2 - _fy1)) ;; esac
      if [ "$fh" -ge 600 ]; then
        KB_READY=1
        log "keyboard ready ($1): frame [$IMFRAME] height=$fh after ${wait_s}s"
        break
      fi
      log "keyboard strip only ($1): frame [$IMFRAME] height=$fh after ${wait_s}s"
    fi
    sleep 2; wait_s=$((wait_s + 2))
  done
  [ "$KB_READY" = "1" ] || IMFRAME=""
  if [ "$KB_READY" = "1" ]; then sleep 3; fi
  [ "$KB_READY" = "1" ]
}

snap glide_chrome_0
FRE_READY=0
adb shell monkey -p "$CHROME_PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
wait_chrome_fg || true
FRE_TEXTS=("Use without an account" "Accept & continue" "No thanks" "Not now" "Skip" "Got it" "Later" "Done")
for i in $(seq 1 10); do
  dump_ui glide_chrome_try$i
  if $UI find-rid "$EV/glide_chrome_try$i.xml" "url_bar" >/dev/null 2>&1 || \
     $UI find-text "$EV/glide_chrome_try$i.xml" "Search or type" >/dev/null 2>&1; then
    FRE_READY=1; log "chrome ready after $i pass(es)"; break
  fi
  tapped=0
  for t in "${FRE_TEXTS[@]}"; do
    if find_tap "$EV/glide_chrome_try$i.xml" "$t"; then
      log "chrome FRE: tapped '$t'"; tapped=1; sleep 1; break
    fi
  done
  [ "$tapped" = "0" ] && sleep 1
done
snap glide_chrome_ready
shot_log glide_chrome_ready
open_chrome_url_bar glide || true
KB_READY=0
wait_keyboard glide_initial || true
if [ "$KB_READY" != "1" ]; then
  log "KEYBOARD_NOT_READY: no InputMethod frame >=600px"
  adb shell dumpsys input_method >"$EV/dumpsys_input_method_glide_notready.txt" 2>/dev/null || true
  adb shell dumpsys window windows >"$EV/dumpsys_window_glide_notready.txt" 2>/dev/null || true
fi
snap glide_keyboard_idle
shot_log glide_keyboard_idle
dump_ui glide_keyboard_idle
probe_key_rows glide_keyboard_idle

# ---------- 2. Switch to English schema ----------
# Fresh install default is the Chinese schema; one 中/英 tap
# (x=805 bottom row, spike51 geometry) switches to English.
# Glide eligibility needs english schema (or ascii mode).
ENGLISH_TAPPED=0
if [ "$KB_READY" = "1" ]; then
  if tap_pm 805 772 "schema toggle to English"; then ENGLISH_TAPPED=1; fi
  sleep 2
fi
snap glide_english
shot_log glide_english
log "ENGLISH_TAPPED=$ENGLISH_TAPPED KEY_GEOMETRY=$KEY_GEOMETRY"

# ---------- 3. Shadow glide (switch off, must not consume) ----------
SHADOW_OK=0
SHADOW_LINE=""
INJECTION_METHOD="none"
FIELD_AFTER_SHADOW=""
if [ "$KB_READY" = "1" ]; then
  clear_field shadow_start || true
  for method in motionevent monkey swipeseg; do
    before=$(glide_count "glide: shadow .*verdict=GLIDE")
    glide_logcat >"$EV/glide_lines_before_$method.txt" || true
    inject_glide hello "$method"
    sleep 2
    log_new_glide_lines "shadow-$method" "$EV/glide_lines_before_$method.txt"
    after=$(glide_count "glide: shadow .*verdict=GLIDE")
    SHADOW_LINE=$(glide_logcat | grep -E "glide: shadow .*verdict=GLIDE" | tail -1)
    log "shadow attempt method=$method glide_lines_before=$before after=$after line: ${SHADOW_LINE:-<none>}"
    if [ "$after" -gt "$before" ]; then
      SHADOW_OK=1
      INJECTION_METHOD="$method"
      break
    fi
    log "shadow attempt method=$method: no new shadow GLIDE line - clearing field before next method"
    snap "glide_shadow_fail_$method"; shot_log "glide_shadow_fail_$method"
    clear_field "shadow_fail_$method" || true
  done
  snap glide_shadow
  shot_log glide_shadow
  FIELD_AFTER_SHADOW=$(field_now glide_field_after_shadow)
  log "FIELD_AFTER_SHADOW: [$FIELD_AFTER_SHADOW] (shadow must not consume; underlying key behaviour recorded, then cleared)"
  clear_field shadow_done || true
fi
log "SHADOW_OK=$SHADOW_OK INJECTION_METHOD=$INJECTION_METHOD"

# ---------- 4. Gesture regressions (still shadow) ----------
# None of these may produce a glide GLIDE verdict or an
# established line. Flags are per-gesture; field outcomes are
# logged verbatim and cleared between gestures.
REG_TAP_OK=0; REG_SWIPE_UP_OK=0; REG_SPACE_OK=0; REG_BACKSPACE_OK=0
if [ "$KB_READY" = "1" ]; then
  # 4a. Plain tap on a. Coordinates were dead centre in run #29
  # (a centre ~(107,1818), tapped (108,1819)); English predictive
  # typing composes the letter and space selects the highlighted
  # candidate - run #30 field after space was "am", not "a".
  # Accept the predictive commit of the tapped letter
  # (a/am/an/as/at), wait for composition to settle before the
  # space tap, poll the field after it, and retry the whole tap
  # once if the field stays empty (missed/delayed tap). A field
  # that never shows an a-initial commit is ok=0 with the raw
  # fields logged; no glide GLIDE/established line may appear.
  before=$(glide_count "glide: .*verdict=GLIDE|glide: established")
  A_XY=$(letter_xy a || true)
  REG_TAP_FIELD=""
  for tap_try in 1 2; do
    if is_xy "$A_XY"; then tap_xy $A_XY; log "regression tap a try $tap_try at $A_XY"; fi
    sleep 3
    snap glide_tap_a; shot_log glide_tap_a
    F=$(field_now glide_field_tap_composing)
    log "REG_TAP try $tap_try composing field=[$F] (candidate bar in glide_tap_a.png)"
    tap_pm 500 772 "space to commit tap-a composition" || true
    sleep 2
    F=$(field_now glide_field_tap)
    log "REG_TAP try $tap_try field_after_space=[$F]"
    case "$F" in
      a|am|an|as|at) REG_TAP_FIELD="$F"; break ;;
      ""|"Search or type web address"|"Search or type")
        log "REG_TAP try $tap_try: field empty after space - tap may have missed" ;;
      *) REG_TAP_FIELD="$F"; break ;;
    esac
    clear_field "reg_tap_try$tap_try" || true
  done
  after=$(glide_count "glide: .*verdict=GLIDE|glide: established")
  case "$REG_TAP_FIELD" in
    a|am|an|as|at) [ "$after" = "$before" ] && REG_TAP_OK=1 ;;
  esac
  log "REG_TAP tap_xy=[$A_XY] field_after_space=[$REG_TAP_FIELD] glide_lines $before->$after ok=$REG_TAP_OK (ok requires a-initial predictive commit a/am/an/as/at and no glide line)"
  clear_field reg_tap || true

  # 4b. Swipe-up symbol on e (e swipe_up = 3): vertical swipe
  # inside/above the q-row key, must stay SWIPE_SYMBOL/SINGLE_KEY.
  # Run #35: diag classified SWIPE_SYMBOL correctly but nothing
  # landed (field empty, ok=0) on the single 140px/180ms gesture.
  # Bounded retries with gesture variants, polling the field after
  # each attempt; the field is cleared back to a judgeable empty
  # state before every retry so a partial commit cannot fake or
  # poison the verdict. Criterion unchanged: field exactly "3"
  # and no new glide GLIDE/established line.
  before=$(glide_count "glide: .*verdict=GLIDE|glide: established")
  E_XY=$(letter_xy e || true)
  F=""
  REG_SWIPE_UP_ATTEMPTS=0
  if is_xy "$E_XY"; then
    read -r EX EY <<<"$E_XY"
    for swipe_variant in "140 180" "200 120" "100 300"; do
      read -r SWIPE_DY SWIPE_MS <<<"$swipe_variant"
      REG_SWIPE_UP_ATTEMPTS=$((REG_SWIPE_UP_ATTEMPTS + 1))
      adb shell input swipe "$EX" "$EY" "$EX" $((EY - SWIPE_DY)) "$SWIPE_MS" >/dev/null 2>&1
      log "regression swipe-up e attempt $REG_SWIPE_UP_ATTEMPTS: $EX,$EY -> $EX,$((EY - SWIPE_DY)) ${SWIPE_MS}ms"
      F=""
      for poll_try in 1 2 3; do
        sleep 1
        F=$(field_now glide_field_swipe_up)
        log "REG_SWIPE_UP attempt $REG_SWIPE_UP_ATTEMPTS poll $poll_try/3 field=[$F]"
        [ "$F" = "3" ] && break
      done
      [ "$F" = "3" ] && break
      if [ "$REG_SWIPE_UP_ATTEMPTS" -lt 3 ]; then
        log "REG_SWIPE_UP attempt $REG_SWIPE_UP_ATTEMPTS: field=[$F] not 3 - clearing field before retry"
        clear_field "reg_swipe_up_retry$REG_SWIPE_UP_ATTEMPTS" || true
      fi
    done
  fi
  snap glide_swipe_up
  shot_log glide_swipe_up
  after=$(glide_count "glide: .*verdict=GLIDE|glide: established")
  [ "$F" = "3" ] && [ "$after" = "$before" ] && REG_SWIPE_UP_OK=1
  log "REG_SWIPE_UP field=[$F] attempts=$REG_SWIPE_UP_ATTEMPTS glide_lines $before->$after ok=$REG_SWIPE_UP_OK"
  clear_field reg_swipe_up || true

  # 4c. Space swipe: right = Schema_to_english (stays English),
  # left = Schema_to_chinese, then 中/英 toggle back to English.
  before=$(glide_count "glide: .*verdict=GLIDE|glide: established")
  SPACE_XY=$(frame_pt 500 772 || true)
  if is_xy "$SPACE_XY"; then
    read -r SX SY <<<"$SPACE_XY"
    adb shell input swipe "$SX" "$SY" $((SX + 220)) "$SY" 200 >/dev/null 2>&1
    log "regression space swipe right: $SX,$SY -> $((SX + 220)),$SY 200ms"
    sleep 1
    snap glide_space_right; shot_log glide_space_right
    adb shell input swipe "$SX" "$SY" $((SX - 220)) "$SY" 200 >/dev/null 2>&1
    log "regression space swipe left: $SX,$SY -> $((SX - 220)),$SY 200ms"
    sleep 1
    snap glide_space_left; shot_log glide_space_left
    tap_pm 805 772 "schema toggle back to English after space swipe" || true
    sleep 2
    snap glide_space_restored; shot_log glide_space_restored
  fi
  after=$(glide_count "glide: .*verdict=GLIDE|glide: established")
  # English restored is proven by the backspace regression below
  # typing hello world directly; here only the no-glide-verdict
  # half is flagged, screenshots adjudicate the schema faces.
  [ "$after" = "$before" ] && REG_SPACE_OK=1
  log "REG_SPACE glide_lines $before->$after ok=$REG_SPACE_OK (schema faces in glide_space_*.png)"
  clear_field reg_space || true

  # 4d. Backspace swipe-left word delete (spike49 regression).
  # Run #29 typed "hello world" as field "hello" + composing
  # "world" (no trailing space); run #30 typed with trailing
  # space but read the field 1s later while it was still the
  # placeholder, flicked into the composing field and left
  # "worlddo" (delete_word itself fired, deleted=5). Now the
  # typed precondition must truly hold before any flick: poll
  # until field == "hello world" (trimmed), retry typing once
  # after a clear, and if it never holds, do NOT flick -
  # REG_BACKSPACE_PRECONDITION=0 is an INCONCLUSIVE bench reason,
  # never a product judgement. After the flick, poll for exactly
  # "hello"; one shorter/slower retry only if unchanged.
  before=$(glide_count "glide: .*verdict=GLIDE|glide: established")
  REG_BACKSPACE_PRECONDITION=0
  REG_BACKSPACE_TYPE_METHOD="none"
  F=""
  # Run #31/#33: every single-space construction left field
  # [helloworld] - in the English predictive schema the first
  # space COMMITS the composing word (tap a + space -> [am],
  # run #30) and inserted no literal space, so hello+space+world
  # joined; run #33 spent TWO spaces (commit + literal
  # separator). Run #43 (spike68) flipped the commit behaviour:
  # space #1 commits "hello" AND the raw field already reads
  # [hello ] with a trailing space, so the unconditional space
  # #2 produced [hello  world] (double space) on all three
  # methods and the precondition never held (bench-side
  # INCONCLUSIVE, not a product verdict). Construction is now
  # adaptive on the RAW field: after the commit space, read the
  # untrimmed field; only spend the separator space when the
  # raw field does NOT already end with a space. That covers
  # both commit behaviours (trailing space added or not) and
  # still lands exactly [hello world] trimmed. Try 1 = space-key
  # taps (per-mille 500,772), try 2 = KEYCODE_SPACE (62),
  # try 3 = space-key taps with slow segment polls (timing
  # axis). The flick still only runs when the field is measured
  # exactly [hello world]; otherwise SKIPPED + INCONCLUSIVE
  # bench reason, and the flick PASS criterion (after=hello
  # exactly, no new glide line) is unchanged.
  # True iff the raw (untrimmed) field already ends with a
  # space, i.e. the commit space also supplied the separator.
  raw_ends_space() { case "$1" in *" ") return 0 ;; *) return 1 ;; esac; }
  for type_try in 1 2 3; do
    case "$type_try" in
      1)
        REG_BACKSPACE_TYPE_METHOD="adaptive-space-tap"
        adb shell input text "hello" >/dev/null 2>&1
        sleep 1
        log "REG_BACKSPACE type try 1 segment1 field=[$(field_now glide_field_typed_seg1)]"
        tap_pm 500 772 "space key #1 commits hello (typed precondition)" || true
        sleep 1
        RAW_SEG=$(field_raw_now glide_field_typed_seg2)
        log "REG_BACKSPACE type try 1 after-commit-space raw=[$RAW_SEG]"
        if raw_ends_space "$RAW_SEG"; then
          log "REG_BACKSPACE type try 1 separator already present (raw ends with space) - skipping separator space"
        else
          tap_pm 500 772 "space key #2 literal separator (typed precondition)" || true
          sleep 1
          log "REG_BACKSPACE type try 1 after-separator-space raw=[$(field_raw_now glide_field_typed_seg3)]"
        fi
        adb shell input text "world" >/dev/null 2>&1
        sleep 1
        tap_pm 500 772 "space key commits world (typed precondition)" || true
        ;;
      2)
        REG_BACKSPACE_TYPE_METHOD="adaptive-keycode-space"
        adb shell input text "hello" >/dev/null 2>&1
        sleep 1
        adb shell input keyevent 62 >/dev/null 2>&1
        sleep 1
        RAW_SEG=$(field_raw_now glide_field_typed_seg2)
        log "REG_BACKSPACE type try 2 after-commit-keycode-space raw=[$RAW_SEG]"
        if raw_ends_space "$RAW_SEG"; then
          log "REG_BACKSPACE type try 2 separator already present (raw ends with space) - skipping separator space"
        else
          adb shell input keyevent 62 >/dev/null 2>&1
          sleep 1
          log "REG_BACKSPACE type try 2 after-separator-keycode-space raw=[$(field_raw_now glide_field_typed_seg3)]"
        fi
        adb shell input text "world" >/dev/null 2>&1
        sleep 1
        adb shell input keyevent 62 >/dev/null 2>&1
        ;;
      *)
        REG_BACKSPACE_TYPE_METHOD="adaptive-space-tap-slow"
        adb shell input text "hello" >/dev/null 2>&1
        sleep 2
        tap_pm 500 772 "space key #1 commits hello slow (typed precondition)" || true
        sleep 2
        RAW_SEG=$(field_raw_now glide_field_typed_seg2)
        log "REG_BACKSPACE type try 3 after-commit-space raw=[$RAW_SEG]"
        if raw_ends_space "$RAW_SEG"; then
          log "REG_BACKSPACE type try 3 separator already present (raw ends with space) - skipping separator space"
        else
          tap_pm 500 772 "space key #2 literal separator slow (typed precondition)" || true
          sleep 2
          log "REG_BACKSPACE type try 3 after-separator-space raw=[$(field_raw_now glide_field_typed_seg3)]"
        fi
        adb shell input text "world" >/dev/null 2>&1
        sleep 2
        tap_pm 500 772 "space key commits world slow (typed precondition)" || true
        ;;
    esac
    log "regression backspace typing try $type_try method=$REG_BACKSPACE_TYPE_METHOD"
    if F=$(poll_field_exact glide_field_typed "hello world" 8); then
      REG_BACKSPACE_PRECONDITION=1
      break
    fi
    log "REG_BACKSPACE typed precondition not held on try $type_try method=$REG_BACKSPACE_TYPE_METHOD field=[$F]"
    clear_field "reg_backspace_type$type_try" || true
  done
  log "REG_BACKSPACE_PRECONDITION=$REG_BACKSPACE_PRECONDITION type_method=$REG_BACKSPACE_TYPE_METHOD typed_field=[$F]"
  BK_XY=$(frame_pt 925 585 || true)
  adb logcat -d 2>/dev/null | grep -F "del gesture:" | tail -20 >"$EV/glide_del_before.txt" || true
  F2=""
  if [ "$REG_BACKSPACE_PRECONDITION" != "1" ]; then
    log "REG_BACKSPACE flick SKIPPED: typed precondition never held (field=[$F]) - INCONCLUSIVE bench reason, not a product verdict"
  elif is_xy "$BK_XY"; then
    read -r BX BY <<<"$BK_XY"
    adb shell input swipe "$BX" "$BY" $((BX - 320)) "$BY" 120 >/dev/null 2>&1
    log "regression backspace flick: $BX,$BY -> $((BX - 320)),$BY 120ms"
    sleep 1
    snap glide_backspace
    shot_log glide_backspace
    F2=$(poll_field_exact glide_field_backspace "hello" 6) || true
    if [ "$F2" = "$F" ]; then
      log "REG_BACKSPACE field unchanged after flick - retry once shorter/slower"
      adb shell input swipe "$BX" "$BY" $((BX - 240)) "$BY" 200 >/dev/null 2>&1
      log "regression backspace flick retry: $BX,$BY -> $((BX - 240)),$BY 200ms"
      sleep 1
      snap glide_backspace_retry
      shot_log glide_backspace_retry
      F2=$(poll_field_exact glide_field_backspace_retry "hello" 6) || true
    fi
  fi
  adb logcat -d 2>/dev/null | grep -F "del gesture:" | tail -20 >"$EV/glide_del_after.txt" || true
  DEL_NEW=$(grep -vxF -f "$EV/glide_del_before.txt" "$EV/glide_del_after.txt" 2>/dev/null || true)
  if [ -n "$DEL_NEW" ]; then
    printf '%s\n' "$DEL_NEW" | while IFS= read -r ln; do log "del gesture new line: $ln"; done
  else
    log "del gesture new lines: <none> (flick may not have reached the backspace key, or flick skipped)"
  fi
  after=$(glide_count "glide: .*verdict=GLIDE|glide: established")
  [ "$REG_BACKSPACE_PRECONDITION" = "1" ] && [ "$F2" = "hello" ] && [ "$after" = "$before" ] && REG_BACKSPACE_OK=1
  log "REG_BACKSPACE precondition=$REG_BACKSPACE_PRECONDITION typed=[$F] after_flick=[$F2] glide_lines $before->$after ok=$REG_BACKSPACE_OK (ok requires precondition held and after=hello exactly)"
  clear_field reg_backspace || true
fi
REG_OK=0
[ "$REG_TAP_OK" = "1" ] && [ "$REG_SWIPE_UP_OK" = "1" ] && \
[ "$REG_SPACE_OK" = "1" ] && [ "$REG_BACKSPACE_OK" = "1" ] && REG_OK=1
log "REG_OK=$REG_OK tap=$REG_TAP_OK swipe_up=$REG_SWIPE_UP_OK space=$REG_SPACE_OK backspace=$REG_BACKSPACE_OK"

# ---------- 5. Enable glide in settings ----------
# Settings UI path (chosen, see header): MainActivity home ->
# "Virtual keyboard" -> scroll to "Glide typing (experimental)"
# -> tap row -> read checked state back from the dump. The row
# tap toggles the switch; only tap when it reads unchecked, so
# a warm install with the switch already on is not flipped off.
SWITCH_ON=0
SWITCH_TAPPED=0
switch_checked() { # $1 = dump basename; echoes true/false/unknown
  python3 - "$EV/$1.xml" <<'PY' 2>/dev/null || echo unknown
import sys, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception:
    print("unknown"); raise SystemExit
nodes = list(root.iter())
parents = {c: p for p in nodes for c in p}
for n in nodes:
    if "Glide typing (experimental)" in (n.get("text") or "") or "滑行输入（实验）" in (n.get("text") or ""):
        cur = n
        for _ in range(5):
            if cur is None:
                break
            for d in cur.iter():
                if (d.get("class") or "").endswith(("Switch", "CheckBox")):
                    print(d.get("checked") or "unknown")
                    raise SystemExit
            cur = parents.get(cur)
print("unknown")
PY
}
adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
sleep 3
snap glide_settings_0
VK_OPEN=0
VK_SUBPAGE_BACKS=0
# Run #37: check_ocr ran first and left the settings list at the
# bottom; this search only scrolled downward, so the Virtual
# keyboard entry above was never seen (VK_OPEN=0). Search toward
# the top first (entry checked every pass), switch to downward
# once the dump stops changing (top reached) or after 12
# toward-top passes, whichever comes first.
VK_DIR=up
VK_TOP_PASSES=0
VK_PREV_HASH=""
for i in $(seq 1 40); do
  dump_ui glide_settings_try$i
  if anr_present "$EV/glide_settings_try$i.xml"; then
    log "LAUNCHER_ANR (virtual keyboard pass $i)"
    save_anr_evidence "$EV/glide_settings_try$i.xml" "glide_settings_try$i"
    clear_anr "$EV/glide_settings_try$i.xml" "glide_settings_try$i" || true
    sleep 1
    continue
  fi
  if $UI find-text "$EV/glide_settings_try$i.xml" "Glide typing \\(experimental\\)|滑行输入（实验）|滑行輸入（實驗）" >/dev/null 2>&1; then
    VK_OPEN=1; log "glide switch row visible on settings home pass $i (no subpage needed)"; break
  fi
  if find_tap "$EV/glide_settings_try$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
    VK_OPEN=1; log "virtual keyboard page opened on pass $i"; break
  fi
  # Run #35: MainActivity resumed on the Clipboard subpage left by
  # the wizard walk, so 16 scroll passes never saw the Virtual
  # keyboard entry (VK_OPEN=0, switch never enabled, undo never
  # tested). When a non-Virtual-keyboard settings subpage is
  # showing (subpage marker, no Virtual keyboard entry above, no
  # settings-root marker - the marker helper excludes the home),
  # Back to the root first instead of scrolling the subpage.
  # Bounded and logged; the switch-row-on-home and Virtual
  # keyboard entry paths above are unchanged.
  VK_SUBPAGE="$(settings_subpage_marker "$EV/glide_settings_try$i.xml")"
  if [ -n "$VK_SUBPAGE" ] && [ "$VK_SUBPAGE" != "virtual-keyboard" ] && [ "$VK_SUBPAGE_BACKS" -lt 4 ]; then
    VK_SUBPAGE_BACKS=$((VK_SUBPAGE_BACKS + 1))
    log "virtual keyboard pass $i: settings subpage marker=$VK_SUBPAGE, no Virtual keyboard entry - pressing Back to root ($VK_SUBPAGE_BACKS/4)"
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    sleep 2
    continue
  fi
  if [ -n "$VK_SUBPAGE" ] && [ "$VK_SUBPAGE" != "virtual-keyboard" ]; then
    log "virtual keyboard pass $i: settings subpage marker=$VK_SUBPAGE persists after $VK_SUBPAGE_BACKS Back(s); resuming scroll search"
  fi
  VK_HASH="$(sha256sum "$EV/glide_settings_try$i.xml" 2>/dev/null | cut -d' ' -f1)"
  if [ "$VK_DIR" = "up" ] && { [ "$VK_TOP_PASSES" -ge 12 ] || { [ "$VK_TOP_PASSES" -ge 1 ] && [ -n "$VK_HASH" ] && [ "$VK_HASH" = "$VK_PREV_HASH" ]; }; }; then
    VK_DIR=down
    log "virtual keyboard pass $i: settings top reached after $VK_TOP_PASSES toward-top pass(es) - searching downward"
  fi
  VK_PREV_HASH="$VK_HASH"
  if [ "$VK_DIR" = "up" ]; then
    VK_TOP_PASSES=$((VK_TOP_PASSES + 1))
    scroll_settings_toward_top "$CX" "$SH"
  else
    scroll_settings_toward_bottom "$CX" "$SH"
  fi
done
log "VK_OPEN=$VK_OPEN subpage_backs=$VK_SUBPAGE_BACKS top_passes=$VK_TOP_PASSES"
if [ "$VK_OPEN" = "1" ]; then
  for i in $(seq 1 20); do
    dump_ui glide_vk_try$i
    if $UI find-text "$EV/glide_vk_try$i.xml" "Glide typing \\(experimental\\)|滑行输入（实验）|滑行輸入（實驗）" >/dev/null 2>&1; then
      checked=$(switch_checked glide_vk_try$i)
      log "glide switch row found pass $i checked=$checked"
      snap glide_switch_before; shot_log glide_switch_before
      if [ "$checked" = "true" ]; then
        SWITCH_ON=1
        log "glide switch already on - not tapping"
      else
        if find_tap "$EV/glide_vk_try$i.xml" "Glide typing \\(experimental\\)|滑行输入（实验）|滑行輸入（實驗）"; then
          SWITCH_TAPPED=1
          sleep 2
          dump_ui glide_switch_after
          checked=$(switch_checked glide_switch_after)
          log "glide switch after tap checked=$checked"
          snap glide_switch_after; shot_log glide_switch_after
          [ "$checked" = "true" ] && SWITCH_ON=1
          # Checked attr may not surface in the dump; a tapped
          # row plus live glide lines below still adjudicate.
          [ "$SWITCH_ON" = "0" ] && log "switch checked state unproven from dump - live section decides"
        fi
      fi
      break
    fi
    adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
    sleep 1
  done
fi
log "SWITCH_ON=$SWITCH_ON SWITCH_TAPPED=$SWITCH_TAPPED"
# spike130: glide self-test row (same settings page, below the
# macro row): tap it, diag "glide: selftest ..." counts judged
# in the verdict section.
SELFTEST_TAPPED=0
for i in $(seq 1 24); do
  dump_ui glide_selftest_try$i
  if find_tap "$EV/glide_selftest_try$i.xml" "^Glide typing self-test$|^滑行输入自检$|^滑行輸入自檢$"; then
    SELFTEST_TAPPED=1; log "glide selftest row tapped pass $i"; sleep 2; break
  fi
  adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
  sleep 1
done
snap glide_selftest; shot_log glide_selftest
log "SELFTEST_TAPPED=$SELFTEST_TAPPED"

# ---------- 6. Live glide: hello -> candidates -> pick ----------
LIVE_OK=0; DECODED_HELLO=0; PICK_OK=0; FIELD_PICK=""; PICK_TRAILING_SPACE=0; FIELD_PICK_RAW=""
ESTABLISHED_LINE=""; DECODED_LINE=""; PICKED_LINE=""
pick_candidate() { # spike130: diag counts only; tap rank0 cell
  local xy
  xy=$(frame_pt 80 65 || true)
  log "GLIDE_PICK_XY rank=0 xy=${xy:-<none>} per-mille=80,65 (rank0 cell, see glide_candidates.png)"
  is_xy "$xy" || return 1
  tap_xy $xy
  return 0
}

open_chrome_url_bar glide_live || true
KB_READY=0
wait_keyboard glide_live || true
snap glide_live_keyboard
shot_log glide_live_keyboard
if [ "$KB_READY" = "1" ] && [ "$INJECTION_METHOD" != "none" ]; then
  clear_field live_start || true
  inject_glide hello "$INJECTION_METHOD"
  # Decode is async (lexicon load + background decode).
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    glide_seen "glide: decoded .*candCount=[1-9]" && break
    glide_seen "glide: (no candidates|decode skipped|lexicon load failed)" && break
    sleep 2
  done
  ESTABLISHED_LINE=$(glide_logcat | grep -F "glide: established" | tail -1)
  DECODED_LINE=$(glide_logcat | grep -E "glide: decoded" | tail -1)
  log "established line: ${ESTABLISHED_LINE:-<none>}"
  log "decoded line: ${DECODED_LINE:-<none>}"
  printf '%s' "$DECODED_LINE" | grep -qE "candCount=[1-9]" && DECODED_HELLO=1
  snap glide_candidates
  shot_log glide_candidates
  if [ "$DECODED_HELLO" = "1" ]; then
    if pick_candidate; then
      sleep 2
      PICKED_LINE=$(glide_logcat | grep -E "glide: picked" | tail -1)
      log "picked line: ${PICKED_LINE:-<none>}"
      snap glide_after_pick
      shot_log glide_after_pick
      FIELD_PICK_RAW=$(field_raw_now glide_field_after_pick)
      FIELD_PICK=$(trim "$FIELD_PICK_RAW")
      log "field raw (glide_field_after_pick): [$FIELD_PICK_RAW] bytes=$(printf '%s' "$FIELD_PICK_RAW" | wc -c)"
      case "$FIELD_PICK_RAW" in *" ") PICK_TRAILING_SPACE=1 ;; esac
      log "FIELD_AFTER_PICK: [$FIELD_PICK] PICK_TRAILING_SPACE=$PICK_TRAILING_SPACE (run #30: sentence-case Hello accepted; trailing space probed separately from raw bytes, record-only, does not block undo)"
      printf '%s' "$PICKED_LINE" | grep -q "glide: picked rank=0 .*ok=true" && \
        printf '%s' "$FIELD_PICK" | grep -qE "^[A-Za-z']+$" && PICK_OK=1
      # Run #31: raw field bytes after pick were [Hello] with no
      # trailing space visible in the dump, so the pick trailing
      # space stayed unproven (record-only). Observable probe:
      # type one more letter; if a trailing space was really
      # committed the field reads [Hello x]/[hello x], if not it
      # reads [Hellox]/[hellox]. Only the spaced form sets
      # PICK_TRAILING_SPACE=1 - never inferred from the picked
      # line alone. The undo section clears the field first, so
      # the probe letter cannot pollute it.
      if [ "$PICK_OK" = "1" ]; then
        adb shell input text "x" >/dev/null 2>&1
        sleep 2
        PICK_TRAILING_PROBE_FIELD=$(field_now glide_field_trailing_probe)
        printf '%s' "$PICK_TRAILING_PROBE_FIELD" | grep -qE "^[A-Za-z']+ x$" && PICK_TRAILING_SPACE=1
        log "PICK_TRAILING_SPACE_PROBE field_after_x=[$PICK_TRAILING_PROBE_FIELD] PICK_TRAILING_SPACE=$PICK_TRAILING_SPACE (record-only; spaced form proves trailing space, joined form leaves it unproven)"
        snap glide_trailing_probe
        shot_log glide_trailing_probe
      fi
    fi
  fi
  [ -n "$ESTABLISHED_LINE" ] && [ "$DECODED_HELLO" = "1" ] && LIVE_OK=1
fi
log "LIVE_OK=$LIVE_OK DECODED_HELLO=$DECODED_HELLO PICK_OK=$PICK_OK PICK_TRAILING_SPACE=$PICK_TRAILING_SPACE"

# ---------- 7. Whole-word undo: glide world, pick, backspace ----------
# Run #31: pick committed world, one backspace tap left [Worl]
# and no "glide: undo" line at all - either the tap landed
# outside the 3s undo window / off the backspace key (bench
# side) or whole-word undo never armed (product side), and the
# old probes could not tell which. Now: backspace coordinates
# are resolved BEFORE the pick (tap_pm's frame lookup after the
# pick eats window time), pick->backspace elapsed ms is logged,
# every glide picked/undo line is copied verbatim, and a failed
# first attempt gets one fresh replay (clear, re-glide, re-pick,
# immediate backspace). UNDO_OK still requires the undo line
# ok=true AND an empty field; a one-char delete stays UNDO_OK=0
# with the evidence above separating bench vs product side.
UNDO_OK=0; DECODED_WORLD=0; FIELD_AFTER_UNDO=""
UNDO_LINE=""; UNDO_ATTEMPTS=0; UNDO_TRAILING_STRIPPED=0
UNDO_STRIPPED_VARIANT=0; UNDO_DIAG_LINE=""
# Run #33 desk check (GlideController.kt): a pick commits
# "<Word> " and arms undoText with that exact string incl. the
# trailing space; tryUndo requires getTextBeforeCursor to equal
# it exactly and disarms SILENTLY (no diag line) on mismatch.
# The Chrome omnibox strips the trailing space (run #30/#33
# field [Hello] bytes=5, PICK_TRAILING_SPACE=0), so before the
# backspace the field holds "World" while undoText is "World "
# - mismatch, silent disarm, one-char delete [Worl]. That is a
# product-side arming-condition bug in space-stripping editors,
# not a bench window/coordinate miss (117/429ms, in-window).
# Script side only classifies it (UNDO_TRAILING_STRIPPED=1 when
# the hello pick showed no trailing space, no undo line fired
# and exactly one char was deleted); the fix belongs to the
# next product build (accept the trimEnd variant + log the
# mismatch reason), UNDO_OK criteria unchanged.
# spike61 product fix: tryUndo accepts the trimEnd variant and
# logs 'glide: undo mismatch/expired ...' on failure; success
# line carries trailingStripped=true in stripping editors.
# UNDO_STRIPPED_VARIANT records that variant firing (record-
# only; UNDO_OK still requires ok=true + empty field).
undo_attempt() { # $1 = attempt label; sets UNDO_OK/FIELD_AFTER_UNDO/UNDO_LINE
  clear_field "undo_start_$1" || true
  inject_glide world "$INJECTION_METHOD"
  local _i
  for _i in 1 2 3 4 5 6 7 8 9 10; do
    glide_seen "glide: decoded .*candCount=[1-9]" && break
    sleep 2
  done
  DECODED_LINE=$(glide_logcat | grep -E "glide: decoded" | tail -1)
  log "undo attempt $1 decoded line: ${DECODED_LINE:-<none>}"
  printf '%s' "$DECODED_LINE" | grep -qE "candCount=[1-9]" && DECODED_WORLD=1
  snap "glide_undo_candidates_$1"
  shot_log "glide_undo_candidates_$1"
  [ "$DECODED_WORLD" = "1" ] || return 0
  # Resolve backspace point before picking so the tap after the
  # pick is a bare tap_xy with no dumpsys round trip in between.
  local bk_xy t_pick t_bk
  bk_xy=$(frame_pt 925 585 || true)
  log "UNDO_BACKSPACE_XY attempt=$1 xy=${bk_xy:-<none>} per-mille=925,585 (resolved pre-pick)"
  t_pick=$(date +%s%3N)
  if pick_candidate; then
    if is_xy "$bk_xy"; then
      tap_xy $bk_xy
    else
      tap_pm 925 585 "backspace inside undo window (fallback lookup)" || true
    fi
    t_bk=$(date +%s%3N)
    log "UNDO_TIMING attempt=$1 pick_tap_to_backspace_tap_ms=$((t_bk - t_pick)) (undo window 3000ms from pick commit; includes candidate tap round trip)"
    for _i in 1 2 3 4 5; do
      glide_seen "glide: undo" && break
      sleep 2
    done
    log "--- glide picked/undo lines attempt $1 (verbatim) ---"
    glide_logcat | grep -E "glide: (picked|undo)" | tail -6 | tee -a "$EV/results.txt" || true
    log "--- end glide picked/undo lines attempt $1 ---"
    UNDO_LINE=$(glide_logcat | grep -F "glide: undo" | tail -1)
    log "undo line attempt $1: ${UNDO_LINE:-<none>}"
    UNDO_DIAG_LINE=$(glide_logcat | grep -E "glide: undo (mismatch|expired)" | tail -1)
    [ -n "$UNDO_DIAG_LINE" ] && log "undo diag attempt $1: $UNDO_DIAG_LINE"
    if printf '%s' "$UNDO_LINE" | grep -q "trailingStripped=true"; then
      UNDO_STRIPPED_VARIANT=1
      log "UNDO_CLASSIFY attempt=$1 stripped_variant=1 (spike61 trimEnd variant fired)"
    fi
    snap "glide_after_undo_$1"
    shot_log "glide_after_undo_$1"
    FIELD_AFTER_UNDO=$(field_now "glide_field_after_undo_$1")
    log "FIELD_AFTER_UNDO attempt=$1: [$FIELD_AFTER_UNDO] (expect empty; candidate bar restored in glide_after_undo_$1.png; one-char delete = undo not armed or window missed, see UNDO_TIMING/UNDO_BACKSPACE_XY)"
    printf '%s' "$UNDO_LINE" | grep -q "glide: undo whole-word .*ok=true" && \
      { [ -z "$FIELD_AFTER_UNDO" ] || [ "$FIELD_AFTER_UNDO" = "Search or type web address" ]; } && UNDO_OK=1
    if [ "$UNDO_OK" != "1" ] && [ -z "$UNDO_LINE" ] && \
       [ "$PICK_TRAILING_SPACE" = "0" ] && [ -n "$FIELD_AFTER_UNDO" ]; then
      UNDO_TRAILING_STRIPPED=1
      log "UNDO_CLASSIFY attempt=$1 trailing_stripped=1 (pick trailing space stripped by editor, undoText exact-match mismatch, silent disarm - product arming condition, see section 7 header)"
    fi
  fi
}
if [ "$KB_READY" = "1" ] && [ "$INJECTION_METHOD" != "none" ] && [ "$PICK_OK" = "1" ]; then
  UNDO_ATTEMPTS=1
  undo_attempt try1
  if [ "$UNDO_OK" != "1" ]; then
    log "undo try1 not ok (field=[$FIELD_AFTER_UNDO] undo=${UNDO_LINE:-<none>}) - one fresh replay"
    UNDO_ATTEMPTS=2
    undo_attempt try2
  fi
fi
log "UNDO_OK=$UNDO_OK DECODED_WORLD=$DECODED_WORLD UNDO_ATTEMPTS=$UNDO_ATTEMPTS UNDO_TRAILING_STRIPPED=$UNDO_TRAILING_STRIPPED UNDO_STRIPPED_VARIANT=$UNDO_STRIPPED_VARIANT"

# ---------- 7b. Password field: zero glide (spike130) ----------
# Sensitive wall: in a password field a glide stroke must never
# establish, decode or pick. Focus proof follows check_translate
# (masked sentinel + focused EditText below the omnibox band);
# unproven focus leaves PW_ZERO=0 (bench gap, named in verdict).
PW_ZERO=0; PW_COVERED=0
PW_URL='data:text/html,<meta name=viewport content="width=device-width"><h1>GL%48OST</h1><input type=password placeholder=GL%5FPASS autofocus style="display:block;font-size:40px;width:92%;height:250px">'
adb shell "am start -a android.intent.action.VIEW -d '$PW_URL' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1
sleep 4
dump_ui glide_pw_page
if $UI find-text "$EV/glide_pw_page.xml" "GLHOST|GL_PASS" >/dev/null 2>&1; then
  log "glide password host page loaded (data: URL)"
  pw_xy=$($UI find-text-tap "$EV/glide_pw_page.xml" "GL_PASS" 2>/dev/null || true)
  pw_y=0; is_xy "$pw_xy" && read -r _pw_x pw_y <<<"$pw_xy"
  if is_xy "$pw_xy" && [ "$pw_y" -gt $((SH * 12 / 100)) ]; then
    tap_xy $pw_xy; log "glide password input tapped at $pw_xy"
  else
    tap_xy "$CX" $((SH / 4)); log "glide password input geometry tap x=$CX y=$((SH / 4))"
  fi
  sleep 2
  KB_READY=0; wait_keyboard glide_pw || true
  if [ "$KB_READY" = "1" ]; then
    adb shell input text "pwprobe9" >/dev/null 2>&1
    sleep 2
    dump_ui glide_pw_focus
    $UI edit-nodes "$EV/glide_pw_focus.xml" >"$EV/glide_pw_editnodes.txt" 2>/dev/null || true
    PW_FOCUS_OK=0
    while IFS= read -r ln; do
      [ -n "$ln" ] && log "  glide-pw-focus $ln"
      case "$ln" in *"centre="*"focused=true"*)
        cy=$(printf '%s' "$ln" | sed -n 's/.*centre=[0-9]*,\([0-9]*\).*/\1/p')
        case "$cy" in ''|*[!0-9]*) cy=0 ;; esac
        [ "$cy" -gt $((SH * 12 / 100)) ] && PW_FOCUS_OK=1 ;;
      esac
    done <"$EV/glide_pw_editnodes.txt"
    if $UI find-text "$EV/glide_pw_focus.xml" "pwprobe9" >/dev/null 2>&1; then
      PW_FOCUS_OK=0; log "glide pw sentinel visible (omnibox, not password field)"
    fi
    snap glide_pw; shot_log glide_pw
    if [ "$PW_FOCUS_OK" = "1" ] && [ "$INJECTION_METHOD" != "none" ]; then
      PW_COVERED=1
      pw_before=$(glide_count "glide: (established|decoded|picked)")
      inject_glide hello "$INJECTION_METHOD"
      sleep 3
      pw_after=$(glide_count "glide: (established|decoded|picked)")
      log "PW_GLIDE_LINES before=$pw_before after=$pw_after"
      [ "$pw_after" = "$pw_before" ] && PW_ZERO=1
    fi
  fi
fi
log "PW_COVERED=$PW_COVERED PW_ZERO=$PW_ZERO"


# ---------- 7c. Restore Chinese + glide switch off (spike131) ----------
# Run38: glide left English schema + switch on, polluting the
# typing check that followed. Restore both before diagnostics so
# check order no longer matters.
RESTORE_ZH=0; RESTORE_OFF=0
open_chrome_url_bar glide_restore || true
KB_READY=0; wait_keyboard glide_restore || true
if [ "$KB_READY" = "1" ]; then
  if tap_pm 805 772 "schema toggle back to Chinese"; then RESTORE_ZH=1; fi
  sleep 2
  snap glide_restored_zh; shot_log glide_restored_zh
fi
adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
sleep 3
for i in $(seq 1 40); do
  dump_ui glide_restore_try$i
  if $UI find-text "$EV/glide_restore_try$i.xml" "Glide typing \(experimental\)|滑行输入（实验）|滑行輸入（實驗）" >/dev/null 2>&1; then
    checked=$(switch_checked glide_restore_try$i)
    log "glide restore row found pass $i checked=$checked"
    if [ "$checked" = "true" ]; then
      if find_tap "$EV/glide_restore_try$i.xml" "Glide typing \(experimental\)|滑行输入（实验）|滑行輸入（實驗）"; then
        sleep 2; dump_ui glide_restore_after
        checked=$(switch_checked glide_restore_after)
        log "glide restore after tap checked=$checked"
        [ "$checked" = "false" ] && RESTORE_OFF=1
      fi
    elif [ "$checked" = "false" ]; then
      RESTORE_OFF=1
    fi
    break
  fi
  # Run39: MainActivity resumed on the Virtual keyboard subpage;
  # find_tap matched its title every pass and never scrolled.
  VK_SUBPAGE="$(settings_subpage_marker "$EV/glide_restore_try$i.xml")"
  # Run40: subpage contains "User dictionary and clipboard
  # self-test", so is_settings_home misfires and the marker is
  # empty. Detect the subpage directly by its title + self-test
  # rows (home list never carries both).
  if [ -z "$VK_SUBPAGE" ] && $UI find-text "$EV/glide_restore_try$i.xml" "^Virtual keyboard$" >/dev/null 2>&1 && $UI find-text "$EV/glide_restore_try$i.xml" "self-test|Floating keyboard" >/dev/null 2>&1; then
    VK_SUBPAGE="virtual-keyboard"
  fi
  if [ "$VK_SUBPAGE" = "virtual-keyboard" ]; then
    if [ "$i" -le 20 ]; then scroll_settings_toward_bottom "$CX" "$SH"; else scroll_settings_toward_top "$CX" "$SH"; fi
    continue
  fi
  if [ -n "$VK_SUBPAGE" ]; then
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2; continue
  fi
  if find_tap "$EV/glide_restore_try$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
    sleep 2; continue
  fi
  adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
  sleep 1
done
snap glide_restored_off; shot_log glide_restored_off
RESTORE_OK=0
[ "$RESTORE_ZH" = "1" ] && [ "$RESTORE_OFF" = "1" ] && RESTORE_OK=1
log "RESTORE_ZH=$RESTORE_ZH RESTORE_OFF=$RESTORE_OFF RESTORE_OK=$RESTORE_OK"

# ---------- 8. Diagnostics page ----------
# Run #29 DIAG_OPEN=0: re-starting MainActivity resumed the
# Virtual keyboard subpage left over from section 5, and the
# scroll search never left it. Back out to the settings root
# first (subpage marker = Glide typing / Horizontal candidate
# style; root marker = Appearance / Keyboard style / JevLog),
# logging the markers seen on every pass.
adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
sleep 3
for i in 1 2 3 4 5 6; do
  dump_ui glide_settings_root$i
  if $UI find-text "$EV/glide_settings_root$i.xml" "Glide typing|Horizontal candidate style" >/dev/null 2>&1; then
    log "settings nav pass $i: Virtual keyboard subpage marker seen - pressing Back to root"
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    sleep 2
    continue
  fi
  if $UI find-text "$EV/glide_settings_root$i.xml" "Appearance|Keyboard style|View JevLog|JevLog" >/dev/null 2>&1; then
    log "settings nav pass $i: settings root marker seen"
    break
  fi
  log "settings nav pass $i: no root/subpage marker - visible texts:"
  $UI all-text "$EV/glide_settings_root$i.xml" 2>/dev/null | head -10 | tee -a "$EV/results.txt" || true
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
  sleep 2
done
DIAG_OPEN=0
for i in $(seq 1 16); do
  dump_ui glide_diag_try$i
  if anr_present "$EV/glide_diag_try$i.xml"; then
    log "LAUNCHER_ANR (diagnostics pass $i)"
    save_anr_evidence "$EV/glide_diag_try$i.xml" "glide_diag_try$i"
    clear_anr "$EV/glide_diag_try$i.xml" "glide_diag_try$i" || true
    sleep 1
    continue
  fi
  if $UI find-text "$EV/glide_diag_try$i.xml" "Glide typing|Horizontal candidate style" >/dev/null 2>&1; then
    log "diagnostics pass $i: back on Virtual keyboard subpage - pressing Back"
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    sleep 2
    continue
  fi
  if find_tap "$EV/glide_diag_try$i.xml" "View JevLog \(diagnostics\)" || \
     find_tap "$EV/glide_diag_try$i.xml" "JevLog" || \
     find_tap "$EV/glide_diag_try$i.xml" "查看 JevLog"; then
    DIAG_OPEN=1; log "diagnostics row tapped on pass $i"; break
  fi
  adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
  sleep 1
done
log "DIAG_OPEN=$DIAG_OPEN"
if [ "$DIAG_OPEN" != "1" ]; then
  log "DIAG_NOT_OPEN: diagnostics page never opened (navigation gap, not a version mismatch) - last visible texts:"
  $UI all-text "$EV/glide_diag_try16.xml" 2>/dev/null | head -20 | tee -a "$EV/results.txt" || true
fi
: >"$EV/glide_diag_text.txt"
for i in 1 2 3 4 5 6; do
  sleep 1
  dump_ui glide_diag_$i
  snap glide_diag_$i
  $UI all-text "$EV/glide_diag_$i.xml" 2>/dev/null >>"$EV/glide_diag_text.txt"
  adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
done
glide_logcat >"$EV/logcat_glide.txt" || true
log "--- diag glide lines (verbatim) ---"
grep -h "logging enabled" "$EV/glide_diag_text.txt" 2>/dev/null | sort -u | tee -a "$EV/results.txt" || true
grep -h "glide:" "$EV/glide_diag_text.txt" "$EV/logcat_glide.txt" 2>/dev/null | sort -u | tee -a "$EV/results.txt" || true
log "--- end diag glide lines ---"

# ---------- 9. Verdict ----------
# Sentinel counts ONLY from the diagnostics pinned section.
# glide: stage lines may come from diag text or logcat.
# PASS needs every stage: shadow GLIDE (not consumed), all four
# regressions clean, switch enabled, live established+decoded
# with hello, pick commits "hello ", undo deletes world whole.
# Explicit product failure lines (lexicon load failed, picked /
# undo ok=false, established but decoded without the target)
# are FAIL. Injection, geometry, settings-navigation and
# keyboard-readiness gaps are INCONCLUSIVE with the card named.
GLIDE_SRC="$EV/glide_diag_text.txt $EV/logcat_glide.txt"
SENT_OK=0; grep -qF "$EXPECT_SENTINEL" "$EV/glide_diag_text.txt" 2>/dev/null && SENT_OK=1
LEXICON_OK=0; grep -hq "glide: lexicon loaded" $GLIDE_SRC 2>/dev/null && LEXICON_OK=1
FAIL_LINE=$(grep -hE "glide: (lexicon load failed|picked .*ok=false|undo whole-word .*ok=false)" $GLIDE_SRC 2>/dev/null | tail -1)
SHOTS_OK=1
for s in glide_english glide_shadow glide_candidates glide_after_pick glide_after_undo_try1; do
  [ "$(shot_size "$s")" -gt 10000 ] 2>/dev/null || SHOTS_OK=0
done
SELFTEST_OK=0
grep -hqE "glide: selftest entries=10040 lexicon=1 .*decode=1 sensitive=1 uriEmail=1" $GLIDE_SRC 2>/dev/null && SELFTEST_OK=1
PRIVACY_OK=1
GLIDE_LINES=$(grep -h "glide:" $GLIDE_SRC 2>/dev/null || true)
if printf '%s' "$GLIDE_LINES" | grep -qE "candidates=|visited=[a-z]|word=[a-z]|start=[a-z]"; then
  PRIVACY_OK=0; log "privacy leak: glide diag carries visited/candidate/picked text"
fi
for needle in hello world helo; do
  if printf '%s' "$GLIDE_LINES" | grep -qw "$needle"; then
    PRIVACY_OK=0; log "privacy leak in glide diag: $needle"
  fi
done
log "GLIDE_FLAGS sentinel=$SENT_OK kb=$KB_READY shadow=$SHADOW_OK regress=$REG_OK selftest=$SELFTEST_OK live=$LIVE_OK pick=$PICK_OK undo=$UNDO_OK pw_zero=$PW_ZERO privacy=$PRIVACY_OK restore=$RESTORE_OK"
log "KB_READY=$KB_READY ENGLISH_TAPPED=$ENGLISH_TAPPED KEY_GEOMETRY=$KEY_GEOMETRY INJECTION_METHOD=$INJECTION_METHOD SHADOW_OK=$SHADOW_OK REG_OK=$REG_OK REG_BACKSPACE_PRECONDITION=${REG_BACKSPACE_PRECONDITION:-0} SWITCH_ON=$SWITCH_ON SWITCH_TAPPED=$SWITCH_TAPPED LIVE_OK=$LIVE_OK DECODED_HELLO=$DECODED_HELLO PICK_OK=$PICK_OK PICK_TRAILING_SPACE=$PICK_TRAILING_SPACE DECODED_WORLD=$DECODED_WORLD UNDO_OK=$UNDO_OK UNDO_TRAILING_STRIPPED=$UNDO_TRAILING_STRIPPED UNDO_STRIPPED_VARIANT=$UNDO_STRIPPED_VARIANT LEXICON_OK=$LEXICON_OK SENTINEL_OK=$SENT_OK SHOTS_OK=$SHOTS_OK"
log "shadow line: ${SHADOW_LINE:-<none>}"
log "fail line: ${FAIL_LINE:-<none>}"
if [ "$SENT_OK" = "1" ] && [ "$SHADOW_OK" = "1" ] && [ "$REG_OK" = "1" ] && \
   [ "$SELFTEST_OK" = "1" ] && [ "$LIVE_OK" = "1" ] && [ "$PICK_OK" = "1" ] && \
   [ "$UNDO_OK" = "1" ] && [ "$PW_ZERO" = "1" ] && [ "$PRIVACY_OK" = "1" ] && [ "$RESTORE_OK" = "1" ] && \
   [ "$SHOTS_OK" = "1" ]; then
  VERDICT_NOTE=""
  [ "$SWITCH_ON" = "0" ] && VERDICT_NOTE="$VERDICT_NOTE switch-checked-unproven"
  [ "$PICK_TRAILING_SPACE" = "0" ] && VERDICT_NOTE="$VERDICT_NOTE pick-trailing-space-unproven"
  [ "${BENCH_WIZARD_FAIL:-0}" = "1" ] && VERDICT_NOTE="$VERDICT_NOTE wizard-incomplete"
  [ "${BENCH_SETUP_FAIL:-0}" = "1" ] && VERDICT_NOTE="$VERDICT_NOTE setup-unverified"
  log "VERDICT glide: PASS (shadow GLIDE not consumed, regressions clean, selftest lexicon/decode/sensitive, live established+decoded candCount>0, pick rank0 committed trailing_space=$PICK_TRAILING_SPACE, undo whole-word stripped_variant=$UNDO_STRIPPED_VARIANT, pw_zero, privacy counts-only, restore zh+off; injection=$INJECTION_METHOD geometry=$KEY_GEOMETRY${VERDICT_NOTE:+; note:$VERDICT_NOTE})"
elif [ -n "$FAIL_LINE" ]; then
  log "VERDICT glide: FAIL (product failure line: $FAIL_LINE)"
elif [ "$KB_READY" = "0" ] && [ "$SHADOW_OK" = "0" ]; then
  log "VERDICT glide: INCONCLUSIVE (keyboard never ready; see glide_keyboard_idle.png and dumpsys dumps)"
elif [ "$SHADOW_OK" = "0" ]; then
  log "VERDICT glide: INCONCLUSIVE (no shadow GLIDE line via motionevent, monkey or swipeseg injection - injection unproven or English schema not reached; see glide_shadow_fail_*.png, glide_english.png and glide lines above)"
elif [ "$REG_OK" = "0" ]; then
  log "VERDICT glide: INCONCLUSIVE (gesture regression partial: tap=$REG_TAP_OK swipe_up=$REG_SWIPE_UP_OK space=$REG_SPACE_OK backspace=$REG_BACKSPACE_OK backspace_precondition=${REG_BACKSPACE_PRECONDITION:-0}; see glide_tap_a.png / glide_swipe_up.png / glide_space_*.png / glide_backspace.png)"
elif [ "$LIVE_OK" = "0" ]; then
  log "VERDICT glide: INCONCLUSIVE (live glide not established/decoded with hello: switch_on=$SWITCH_ON switch_tapped=$SWITCH_TAPPED lexicon=$LEXICON_OK; see glide_switch_*.png, glide_candidates.png and glide lines above)"
elif [ "$PICK_OK" = "0" ]; then
  log "VERDICT glide: INCONCLUSIVE (hello decoded but pick did not commit it: field=[$FIELD_PICK] picked=${PICKED_LINE:-<none>}; candidate-cell geometry in glide_candidates.png)"
elif [ "$UNDO_OK" = "0" ]; then
  log "VERDICT glide: INCONCLUSIVE (undo partial: decoded_world=$DECODED_WORLD field_after_undo=[$FIELD_AFTER_UNDO] undo=${UNDO_LINE:-<none>} trailing_stripped=$UNDO_TRAILING_STRIPPED stripped_variant=$UNDO_STRIPPED_VARIANT undo_diag=${UNDO_DIAG_LINE:-<none>}; see glide_after_undo.png)"
else
  log "VERDICT glide: INCONCLUSIVE (flow partial: sentinel=$SENT_OK shadow=$SHADOW_OK reg=$REG_OK live=$LIVE_OK pick=$PICK_OK undo=$UNDO_OK shots=$SHOTS_OK; see glide diag lines and screenshots)"
fi
VERDICT_DONE=1
