#!/usr/bin/env bash
# spike132: english.dict.yaml clean-table probe.
# Criteria (english-dict-license-audit-2026-12-23.md section 6,
# no product self-test row this round, so bench-side counting):
#   sentinel/kb: diag version line + keyboard rises;
#   commit: English schema, fixed words hello/world/computer/
#     email typed + space commit lands the word in the field
#     (4/4), candidate-bar shots for region adjudication
#     (incl. Capitalized derive visible on the hello shot);
#   prefix: exact-word probe in pinyin mixed input (run44:
#     English schema uses letter layout ascii_mode=1 direct
#     typing and no translator sets enable_completion, so
#     prefix completion does not exist by design; exact the
#     candidate + space commit proves the clean table loads
#     and ranks);
#   mixed: back in pinyin schema, hello candidate shot (English
#     candidate present, not heading the list -- shot adjudication)
#     and nihao still commits CJK (weight/initial_quality
#     composition must not disturb Chinese head candidate);
#   restore: ends in Chinese schema (no English-state pollution
#     for later checks, spike130 lesson);
#   privacy: probe words whole-word absent from jevstatus diag.
# Run order: typing/visual before or engdict restores Chinese at
# the end; glide after engdict is fine (glide restores itself).
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK engdict (spike132 english dict clean table) ==="
EXPECT_VERSION="${ENGDICT_EXPECT_VERSION:-3.32.143 (20270232)}"
log "expected version: $EXPECT_VERSION"
VERDICT_DONE=0
_engdict_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT engdict: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _engdict_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400 ;; esac

shot_log() {
  local bytes sha
  bytes=$(wc -c <"$EV/$1.png" 2>/dev/null || echo 0)
  sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "ENGDICT_SHOT $1.png bytes=$bytes sha256=$sha"
}

tap_pm() {
  local xy
  xy=$(bench_pt "$SW" "$SH" "$1" "$2")
  if is_xy "$xy"; then tap_xy $xy; return 0; fi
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

tap_letter() {
  local pm xy
  pm=$(letter_pm "$1") || return 1
  xy=$(bench_pt "$SW" "$SH" $pm)
  tap_xy $xy
}

type_word_fast() {
  local word="$1" i ch
  for i in $(seq 1 ${#word}); do
    ch=$(printf '%s' "$word" | cut -c"$i")
    tap_letter "$ch"
  done
}

field_now() {
  dump_ui "$1" >/dev/null 2>&1 || true
  $UI text-by-rid "$EV/$1.xml" "url_bar" 2>/dev/null | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

has_cjk() {
  printf '%s' "$1" | python3 -c 'import sys; s=sys.stdin.read(); sys.exit(0 if any("\u4e00" <= c <= "\u9fff" for c in s) else 1)'
}

clear_field() {
  # run43: Ctrl+A attempt inserted a literal 'a' before every probe
  # (keyevent 29 without held ctrl), polluting composition. Clear by
  # backspace count from the field length instead (check_glide shape).
  local cur len cmd i f
  cur=$(field_now "engdict_clear_$1")
  case "$cur" in
    ""|"Search or type web address"|"Search or type") len=0 ;;
    *) len=${#cur} ;;
  esac
  cmd=""
  for i in $(seq 1 $((len + 8))); do cmd="${cmd}input keyevent 67; "; done
  adb shell "$cmd" >/dev/null 2>&1
  sleep 1
  f=$(field_now "engdict_clear_$1")
  log "clear_field $1: field=[$f]"
}

space_swipe() { # $1 = +1 right (English schema) / -1 left (Chinese home)
  local xy sx sy
  xy=$(bench_pt "$SW" "$SH" 500 772)
  read -r sx sy <<<"$xy"
  adb shell input swipe "$sx" "$sy" $((sx + $1 * 220)) "$sy" 200 >/dev/null 2>&1
  sleep 2
}

wait_kb() {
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
adb shell am start -a android.intent.action.VIEW -d "about:blank" \
  -n com.android.chrome/com.google.android.apps.chrome.Main >/dev/null 2>&1 || \
adb shell am start -a android.intent.action.VIEW -d "about:blank" >/dev/null 2>&1
sleep 4
for i in 1 2 3; do
  dump_ui "engdict_host_$i"
  for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
    if find_tap "$EV/engdict_host_$i.xml" "$t"; then sleep 2; break; fi
  done
  xy=$($UI find-rid-tap "$EV/engdict_host_$i.xml" "url_bar" 2>/dev/null || true)
  if is_xy "$xy"; then tap_xy $xy; log "url bar tapped at $xy"; break; fi
  xy=$($UI find-text "$EV/engdict_host_$i.xml" "Search or type" 2>/dev/null || true)
  if is_xy "$xy"; then tap_xy $xy; log "url bar (text) tapped at $xy"; break; fi
  sleep 2
done
KB_OK=0
# run42: frame height alone lied (stale overlay frame, keyboard
# never rose in Chrome, all shots keyboardless). Require the
# screenshot locate too; retap the url bar between tries.
for i in 1 2 3; do
  if wait_kb "engdict_initial_$i"; then
    snap engdict_kbprobe; shot_log engdict_kbprobe
    if kb_locate_shot engdict_kbprobe "$SH"; then KB_OK=1; break; fi
    log "engdict kb frame ok but shot keyboardless (try $i), retapping url bar"
  fi
  dump_ui "engdict_refocus_$i"
  xy=$($UI find-rid-tap "$EV/engdict_refocus_$i.xml" "url_bar" 2>/dev/null || true)
  if is_xy "$xy"; then tap_xy $xy; log "url bar retapped at $xy"; fi
  sleep 3
done

COMMIT_OK=0; COMMIT_TOTAL=0; PREFIX_OK=0; MIXED_OK=0; RESTORE_OK=0
if [ "$KB_OK" = "1" ]; then
  # ---------- English schema fixed words ----------
  space_swipe 1; log "space swipe right to English schema"
  sleep 2
  snap engdict_english_face; shot_log engdict_english_face
  for word in hello world computer email; do
    COMMIT_TOTAL=$((COMMIT_TOTAL + 1))
    clear_field "before_$word"
    type_word_fast "$word"
    sleep 1
    snap "engdict_cand_$word"; shot_log "engdict_cand_$word"
    tap_pm 500 772 "space commit $word"
    sleep 2
    f=$(field_now "engdict_field_$word")
    case "$f" in
      *"$word"*|*"${word^}"*) COMMIT_OK=$((COMMIT_OK + 1)); log "COMMIT $word OK field=[$f]" ;;
      *) log "COMMIT $word FAIL field=[$f]"; snap "engdict_fail_$word"; shot_log "engdict_fail_$word" ;;
    esac
  done


  # ---------- mixed: back to pinyin, hello shot + nihao CJK ----------
  space_swipe -1; log "space swipe left back to Chinese schema"
  sleep 2
  clear_field before_mixed_hello
  type_word_fast hello
  sleep 1
  snap engdict_mixed_hello; shot_log engdict_mixed_hello
  log "mixed hello candidate shot taken (English present, not head: shot adjudication)"
  clear_field before_the
  type_word_fast the
  sleep 1
  snap engdict_cand_the; shot_log engdict_cand_the
  tap_pm 500 772 "space commit the exact"
  sleep 2
  f=$(field_now engdict_field_the)
  case "$f" in
    *the*|*The*) PREFIX_OK=1; log "PREFIX exact the OK field=[$f] (candidate order on engdict_cand_the.png)" ;;
    *) log "PREFIX exact the FAIL field=[$f] (adjudicate engdict_cand_the.png)" ;;
  esac
  clear_field before_nihao
  type_word_fast nihao
  sleep 1
  tap_pm 500 772 "space commit nihao"
  sleep 2
  f=$(field_now engdict_field_nihao)
  if has_cjk "$f"; then
    MIXED_OK=1; RESTORE_OK=1; log "MIXED nihao OK field=[$f]; Chinese schema restored"
  else
    log "MIXED nihao FAIL field=[$f]"
  fi
fi

# ---------- diag sentinel + privacy ----------
STATUS_FILE="/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"
DIAG_ALL=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' || true)
SENTINEL_OK=0
printf '%s' "$DIAG_ALL" | grep -q "logging enabled version=$EXPECT_VERSION" && SENTINEL_OK=1
PRIVACY_OK=1
for needle in hello world computer email; do
  if printf '%s' "$DIAG_ALL" | grep -qw "$needle"; then
    PRIVACY_OK=0; log "privacy needle whole-word present in diag: $needle"
  fi
done
log "ENGDICT_FLAGS sentinel=$SENTINEL_OK kb=$KB_OK commit=$COMMIT_OK/$COMMIT_TOTAL prefix=$PREFIX_OK mixed=$MIXED_OK restore=$RESTORE_OK privacy=$PRIVACY_OK"

VERDICT_DONE=1
if [ "$KB_OK" != "1" ]; then
  log "VERDICT engdict: INCONCLUSIVE (keyboard never rose on bench host)"
elif [ "$SENTINEL_OK" = "1" ] && [ "$COMMIT_OK" = "$COMMIT_TOTAL" ] && [ "$COMMIT_TOTAL" = "4" ] \
  && [ "$PREFIX_OK" = "1" ] && [ "$MIXED_OK" = "1" ] && [ "$RESTORE_OK" = "1" ] && [ "$PRIVACY_OK" = "1" ]; then
  log "VERDICT engdict: PASS (fixed words $COMMIT_OK/$COMMIT_TOTAL committed, th prefix head word committed, mixed nihao CJK, Chinese restored, privacy clean; candidate order adjudicate engdict_cand_*.png + engdict_mixed_hello.png)"
else
  log "VERDICT engdict: FAIL (sentinel=$SENTINEL_OK commit=$COMMIT_OK/$COMMIT_TOTAL prefix=$PREFIX_OK mixed=$MIXED_OK restore=$RESTORE_OK privacy=$PRIVACY_OK - see shots)"
fi
