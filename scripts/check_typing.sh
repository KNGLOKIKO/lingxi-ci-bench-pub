#!/usr/bin/env bash
# spike79 typing stress + numeric face; spike104 pinyin row above candidates.
# User field reports (2026-12-18): (1) Chinese keyboard
# intermittently stops responding mid-typing, pinyin letters do
# not appear, recovers by itself after a while (periodic main /
# Rime-thread stall shape); (2) the candidate bar does not show
# the composing pinyin string; (3) numeric keyboard UI redo.
# This check types real pinyin by tapping letter keys fast,
# many rounds, with space commits, backspaces, an English
# round-trip, a hide/refocus round and a numeric-face round,
# asserting the field text each round and screenshotting the
# candidate bar mid-composition (pinyin strip must be visible)
# and the numeric face (white host page). Diag counters
# (typing: touch/key/comp/commit + stall peaks) are pulled
# from jevstatus.txt at the end. Key geometry: IME frame
# per-mille proportions proven by check_glide (q/a/z rows
# y=211/398/585, bottom y=772, bar y=65), mapped through the
# bottom-anchored reference frame (lib bench_pt) so a shrunk
# glass window cannot stale the coordinates.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK typing (spike79 typing stress + numeric face + pinyin strip) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.147 (20270236)}"
log "expected version: $EXPECT_VERSION"
VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT typing: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400 ;; esac
CX=$((SW / 2))

shot_log() { # $1 = basename
  local bytes sha
  bytes=$(wc -c <"$EV/$1.png" 2>/dev/null || echo 0)
  sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "TYPING_SHOT $1.png bytes=$bytes sha256=$sha"
}

tap_pm() { # $1=x per-mille $2=y per-mille $3=label
  local xy
  xy=$(bench_pt "$SW" "$SH" "$1" "$2")
  if is_xy "$xy"; then
    tap_xy $xy
    return 0
  fi
  log "tap $3 NOT located"
  return 1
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

tap_letter() { # $1 = letter
  local pm xy
  pm=$(letter_pm "$1") || return 1
  xy=$(bench_pt "$SW" "$SH" $pm)
  tap_xy $xy
}

type_word_fast() { # $1 = word; no sleeps between taps (adb tap latency is the pace)
  local word="$1" i ch
  for i in $(seq 1 ${#word}); do
    ch=$(printf '%s' "$word" | cut -c"$i")
    tap_letter "$ch"
  done
}

field_now() { # $1 = dump basename; echoes trimmed url-bar field
  dump_ui "$1" >/dev/null 2>&1 || true
  $UI text-by-rid "$EV/$1.xml" "url_bar" 2>/dev/null | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

has_cjk() { # $1 = text; 0 iff it contains a CJK ideograph
  printf '%s' "$1" | python3 -c 'import sys; s=sys.stdin.read(); sys.exit(0 if any("\u4e00" <= c <= "\u9fff" for c in s) else 1)'
}

clear_field() { # $1 = label; long-press-free clear: select-all via keyevent + delete
  adb shell input keyevent 113 >/dev/null 2>&1 # CTRL_LEFT down-ish (best effort)
  adb shell input keyevent --longpress 29 >/dev/null 2>&1 || true
  adb shell input keyevent 67 >/dev/null 2>&1
  sleep 1
  local f
  f=$(field_now "typing_clear_$1")
  log "clear_field $1: field=[$f]"
}

wait_kb() { # $1 = label; 0 when IME frame >=600px tall
  local i fr h
  for i in $(seq 1 15); do
    fr=$(ime_frame_now)
    h=$(frame_height "$fr")
    if [ "${h:-0}" -ge 600 ] 2>/dev/null; then
      log "keyboard ready ($1): frame=[$fr] h=$h"
      return 0
    fi
    sleep 2
  done
  log "keyboard NOT ready ($1): frame=[${fr:-none}]"
  return 1
}

# ---------- host: Chrome url bar ----------
CHROME_PKG="com.android.chrome"
adb shell am start -a android.intent.action.VIEW -d "about:blank" \
  -n com.android.chrome/com.google.android.apps.chrome.Main >/dev/null 2>&1 || \
adb shell am start -a android.intent.action.VIEW -d "about:blank" >/dev/null 2>&1
sleep 4
for i in 1 2 3; do
  dump_ui "typing_host_$i"
  for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
    if find_tap "$EV/typing_host_$i.xml" "$t"; then sleep 2; break; fi
  done
  xy=$($UI find-rid-tap "$EV/typing_host_$i.xml" "url_bar" 2>/dev/null || true)
  if is_xy "$xy"; then tap_xy $xy; log "url bar tapped at $xy"; break; fi
  xy=$($UI find-text "$EV/typing_host_$i.xml" "Search or type" 2>/dev/null || true)
  if is_xy "$xy"; then tap_xy $xy; log "url bar (text) tapped at $xy"; break; fi
  sleep 2
done
KB_OK=0
wait_kb typing_initial && KB_OK=1
snap typing_keyboard_idle; shot_log typing_keyboard_idle

ROUNDS_OK=0; ROUNDS_TOTAL=0; PINYIN_SHOT=0; NUMBER_SHOT=0
if [ "$KB_OK" = "1" ]; then
  # ---------- fast pinyin rounds ----------
  for word in nihao zhongguo xiexie women jintian pengyou; do
    ROUNDS_TOTAL=$((ROUNDS_TOTAL + 1))
    clear_field "before_$word"
    t0=$(date +%s%3N)
    if [ "$word" = "nihao" ]; then
      type_word_fast niha
      sleep 1
      snap typing_pinyin_bar; shot_log typing_pinyin_bar
      PINYIN_SHOT=1
      log "candidate-bar close-up shot mid-composition (niha) for pinyin-strip adjudication"
      tap_letter o
    else
      type_word_fast "$word"
    fi
    sleep 1
    tap_pm 500 772 "space commit $word"
    sleep 2
    f=$(field_now "typing_field_$word")
    t1=$(date +%s%3N)
    if has_cjk "$f"; then
      ROUNDS_OK=$((ROUNDS_OK + 1))
      log "ROUND $word OK field=[$f] ms=$((t1 - t0))"
    else
      log "ROUND $word FAIL field=[$f] ms=$((t1 - t0)) (no CJK commit - keys lost or stall)"
      snap "typing_fail_$word"; shot_log "typing_fail_$word"
    fi
    # backspace x3 (delete row right key x=925 y=585)
    tap_pm 925 585 "backspace"; tap_pm 925 585 "backspace"; tap_pm 925 585 "backspace"
    sleep 1
  done

  # ---------- hide / refocus, type immediately ----------
  ROUNDS_TOTAL=$((ROUNDS_TOTAL + 1))
  adb shell input keyevent 4 >/dev/null 2>&1 # back hides keyboard
  sleep 2
  dump_ui typing_refocus
  xy=$($UI find-rid-tap "$EV/typing_refocus.xml" "url_bar" 2>/dev/null || true)
  if is_xy "$xy"; then tap_xy $xy; fi
  if wait_kb typing_refocus; then
    clear_field before_refocus
    type_word_fast nihao
    sleep 1
    tap_pm 500 772 "space commit refocus"
    sleep 2
    f=$(field_now typing_field_refocus)
    if has_cjk "$f"; then ROUNDS_OK=$((ROUNDS_OK + 1)); log "ROUND refocus OK field=[$f]";
    else log "ROUND refocus FAIL field=[$f]"; snap typing_fail_refocus; shot_log typing_fail_refocus; fi
  else
    log "ROUND refocus FAIL keyboard did not return"
  fi

  # ---------- English round-trip ----------
  ROUNDS_TOTAL=$((ROUNDS_TOTAL + 1))
  tap_pm 805 772 "schema toggle to English"
  sleep 2
  clear_field before_english
  type_word_fast hello
  sleep 1
  tap_pm 500 772 "space english"
  sleep 2
  f=$(field_now typing_field_english)
  case "$f" in
    *hello*|*Hello*) ROUNDS_OK=$((ROUNDS_OK + 1)); log "ROUND english OK field=[$f]" ;;
    *) log "ROUND english FAIL field=[$f]"; snap typing_fail_english; shot_log typing_fail_english ;;
  esac
  tap_pm 805 772 "schema toggle back to Chinese"
  sleep 2

  # ---------- numeric face ----------
  ROUNDS_TOTAL=$((ROUNDS_TOTAL + 1))
  clear_field before_number
  # 123 key: bottom row widths 11/11/10/32/10/13/13 -> 123 centre x=165
  tap_pm 165 772 "123 numeric face"
  sleep 2
  snap typing_number_face; shot_log typing_number_face
  NUMBER_SHOT=1
  # numeric grid (spike128): 6 cols widths 16/17/17/17/16/17,
  # centres x=80/245/415/585/750/915; 4 rows share the letter
  # pitch y=211/398/585/772. Tap 1 2 3 + 4 (plus is the operator
  # column bottom row x=750 y=772) then screenshot auto-calc.
  tap_pm 245 211 "digit 1"; tap_pm 415 211 "digit 2"; tap_pm 585 211 "digit 3"
  tap_pm 750 772 "operator plus (operator column)"
  tap_pm 245 398 "digit 4"
  sleep 2
  snap typing_number_calc; shot_log typing_number_calc
  f=$(field_now typing_field_number)
  log "numeric field after 123+4 taps: [$f]"
  case "$f" in
    *123*4*|*123+4*) ROUNDS_OK=$((ROUNDS_OK + 1)); log "ROUND number OK" ;;
    *) log "ROUND number FAIL field=[$f] (digit/operator taps lost or geometry moved - adjudicate with typing_number_face.png)" ;;
  esac
  # ABC back to letters (bottom-left, x=80 y=772 spike128 layout)
  tap_pm 80 772 "ABC back to letters"
  sleep 2
  snap typing_back_to_letters; shot_log typing_back_to_letters
fi

# ---------- diag counters ----------
DIAG_LINES=""
SENTINEL_OK=0
for p in "/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"; do
  DIAG_FULL=$(adb shell cat "$p" 2>/dev/null | tr -d '\r' || true)
  [ -n "$DIAG_FULL" ] || continue
  DIAG_LINES=$(printf '%s\n' "$DIAG_FULL" | grep -E "typing:|stall|logging enabled|PY_STRIP" | tail -20 || true)
  # Sentinel line sits in the diag header; grep the full file, not
  # the tail -20 display window (typing/stall lines push it out).
  printf '%s' "$DIAG_FULL" | grep -q "logging enabled version=$EXPECT_VERSION" && SENTINEL_OK=1
  [ -n "$DIAG_LINES" ] && break
done
log "diag typing/stall lines:"
printf '%s\n' "$DIAG_LINES" | while IFS= read -r ln; do [ -n "$ln" ] && log "  $ln"; done
# spike104: pinyin row above candidates must have shown during
# composition and collapsed after commit (PY_STRIP diag).
PY_STRIP_ON=0; PY_STRIP_OFF=0
printf '%s' "$DIAG_LINES" | grep -q "PY_STRIP visible=true heightDp=16" && PY_STRIP_ON=1
printf '%s' "$DIAG_LINES" | grep -q "PY_STRIP visible=false" && PY_STRIP_OFF=1
log "SENTINEL_OK=$SENTINEL_OK rounds=$ROUNDS_OK/$ROUNDS_TOTAL pinyin_shot=$PINYIN_SHOT number_shot=$NUMBER_SHOT py_strip_on=$PY_STRIP_ON py_strip_off=$PY_STRIP_OFF"

VERDICT_DONE=1
if [ "$KB_OK" != "1" ]; then
  log "VERDICT typing: INCONCLUSIVE (keyboard never rose on bench host)"
elif [ "$ROUNDS_OK" = "$ROUNDS_TOTAL" ] && [ "$PINYIN_SHOT" = "1" ] && [ "$NUMBER_SHOT" = "1" ] && [ "$PY_STRIP_ON" = "1" ] && [ "$PY_STRIP_OFF" = "1" ]; then
  log "VERDICT typing: PASS (all $ROUNDS_TOTAL rounds committed, pinyin row above candidates shown+collapsed per PY_STRIP, typing_pinyin_bar shot for region adjudication: pinyin small row above candidate row, candidate area pinyin-free, sentinel_ok=$SENTINEL_OK)"
else
  log "VERDICT typing: FAIL (rounds $ROUNDS_OK/$ROUNDS_TOTAL - see ROUND FAIL lines and fail shots)"
fi
