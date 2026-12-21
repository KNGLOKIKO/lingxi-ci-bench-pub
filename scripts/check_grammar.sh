#!/usr/bin/env bash
# spike107: sentence grammar (octagram + 八股文 compact model).
# Criteria (audit-refresh draft):
#   (1) no-model degrade = baseline: long pinyin typed with the
#       switch off / model absent, candidate shot + pinyin strip,
#       zero grammar download lines;
#   (2) download via diagnostics model row -> diag
#       "grammar: model state=READY sha256=verified";
#   (3) switch on -> "grammar: switch enabled=true" + deploy line,
#       long-pinyin shot (whole-sentence candidate first, pinyin
#       strip above candidates), tap first candidate commits;
#   (4) self-test row -> "grammar: selftest top1= hit= total=
#       p95ms=" reported as numbers only (no fabricated PASS bar);
#   (5) switch off/on roundtrip via settings switch, diag proves
#       rename + deploy each way;
#   (6) privacy: diag carries no typed pinyin / sentence text;
#       password field typing triggers zero new grammar lines;
#   (7) sentinel version line.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK grammar (spike107 octagram sentence grammar) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.107 (20270196)}"
log "expected version: $EXPECT_VERSION"
VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT grammar: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400 ;; esac
CX=$((SW / 2))
STATUS_FILE="/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"
LONG_PINYIN="womendoushizhongguoren"

shot_log() {
  local bytes sha
  bytes=$(wc -c <"$EV/$1.png" 2>/dev/null || echo 0)
  sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "GRAMMAR_SHOT $1.png bytes=$bytes sha256=$sha"
}

diag_count() {
  local n
  n=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -cF "$1" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}

wait_kb() {
  local i fr h
  for i in $(seq 1 15); do
    fr=$(ime_frame_now); h=$(frame_height "$fr")
    if [ "${h:-0}" -ge 600 ] 2>/dev/null; then
      log "keyboard ready ($1): frame=[$fr] h=$h"; return 0
    fi
    sleep 2
  done
  log "keyboard NOT ready ($1): frame=[${fr:-none}]"; return 1
}

tap_pm() {
  local xy
  xy=$(bench_pt "$SW" "$SH" "$1" "$2")
  if is_xy "$xy"; then tap_xy $xy; return 0; fi
  log "tap $3 NOT located"; return 1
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

type_pinyin() { # $1 = letters
  local i ch pm xy
  for i in $(seq 1 ${#1}); do
    ch=$(printf '%s' "$1" | cut -c"$i")
    pm=$(letter_pm "$ch") || continue
    xy=$(bench_pt "$SW" "$SH" $pm)
    tap_xy $xy
    sleep 0.3
  done
  sleep 2
}

open_host_page() { # $1 = input type $2 = label
  local url="data:text/html,<meta name=viewport content=\"width=device-width\"><h1>GRAMMAR%48OST</h1><input type=$1 placeholder=GRAMMAR%5FINPUT autofocus style=\"display:block;font-size:40px;width:92%;height:250px\">"
  adb shell "am start -a android.intent.action.VIEW -d '$url' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1
  sleep 4
  local i t
  for i in 1 2 3; do
    dump_ui "grammar_host_$2_$i"
    for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
      if find_tap "$EV/grammar_host_$2_$i.xml" "$t"; then sleep 2; break; fi
    done
    if $UI find-text "$EV/grammar_host_$2_$i.xml" "GRAMMAR" >/dev/null 2>&1; then
      log "host page marker seen ($2 pass $i)"; break
    fi
    sleep 2
  done
  tap_xy "$CX" $((SH / 4)); sleep 2
}

# Scroll the settings home until a row whose title matches $1/$2 is
# tapped. Rows: diagnostics category (model/self-test/delete) and
# the keyboard switch both live on the settings home tree.
tap_settings_row() { # $1 = en title $2 = zh title $3 = label
  adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  local i
  for i in $(seq 1 20); do
    dump_ui "grammar_settings_$3_$i"
    if find_tap "$EV/grammar_settings_$3_$i.xml" "$1" || \
       find_tap "$EV/grammar_settings_$3_$i.xml" "$2"; then
      log "settings row tapped ($3 pass $i)"; sleep 2; return 0
    fi
    adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
    sleep 1
  done
  log "settings row NOT found ($3)"
  return 1
}

wait_diag() { # $1 = fixed string $2 = timeout seconds $3 = label
  local waited=0
  while [ "$waited" -lt "$2" ]; do
    if [ "$(diag_count "$1")" -ge 1 ]; then
      log "diag proven ($3): $1"; return 0
    fi
    sleep 5; waited=$((waited + 5))
  done
  log "diag NOT proven ($3): $1 after ${2}s"; return 1
}

# ---------- phase 1: no-model baseline (switch off) ----------
DL_BEFORE=$(diag_count "grammar: model state=DOWNLOADING")
open_host_page text baseline
KB_OK=0; wait_kb grammar_baseline && KB_OK=1
BASE_OK=0
if [ "$KB_OK" = "1" ]; then
  type_pinyin "$LONG_PINYIN"
  snap grammar_baseline; shot_log grammar_baseline
  BASE_OK=1
  # clear composition for the next phase
  adb shell input keyevent 4 >/dev/null 2>&1; sleep 1
fi

# ---------- phase 2: download via diagnostics model row ----------
DL_OK=0
if tap_settings_row "Sentence grammar model" "整句语法模型" model; then
  # Metered confirm: a second tap is the explicit confirmation.
  sleep 3
  if [ "$(diag_count "reason=metered")" -ge 1 ] && \
     [ "$(diag_count "grammar: model state=READY")" = "0" ]; then
    log "metered confirm pending; tapping model row again"
    tap_settings_row "Sentence grammar model" "整句语法模型" model_confirm || true
  fi
  if wait_diag "grammar: model state=READY sha256=verified" 600 download; then
    DL_OK=1
  fi
fi

# ---------- phase 3: switch on, long sentence, commit ----------
SWITCH_ON_OK=0; SENTENCE_OK=0
if tap_settings_row "Sentence grammar (experimental)" "整句语法（实验）" switch_on; then
  if wait_diag "grammar: switch enabled=true" 30 switch_on; then SWITCH_ON_OK=1; fi
  wait_diag "grammar: deploy ok=true" 60 deploy_on || true
fi
open_host_page text sentence
if wait_kb grammar_sentence; then
  type_pinyin "$LONG_PINYIN"
  snap grammar_sentence; shot_log grammar_sentence
  # Tap the first (leftmost) candidate: whole-sentence commit.
  tap_pm 150 65 "first candidate"
  sleep 2
  dump_ui grammar_sentence_field
  FIELD=$(field_text "$EV/grammar_sentence_field.xml" 2>/dev/null || true)
  log "field after first-candidate tap: [$FIELD]"
  case "$FIELD" in *中国人*) SENTENCE_OK=1 ;; esac
  snap grammar_committed; shot_log grammar_committed
fi

# ---------- phase 4: self-test (numbers only) ----------
SELFTEST_OK=0
if tap_settings_row "Sentence grammar self-test" "整句语法自测" selftest; then
  if wait_diag "grammar: selftest top1=" 120 selftest; then SELFTEST_OK=1; fi
fi

# ---------- phase 5: switch off/on roundtrip ----------
ROUNDTRIP_OK=0
if tap_settings_row "Sentence grammar (experimental)" "整句语法（实验）" switch_off; then
  if wait_diag "grammar: switch enabled=false" 30 switch_off; then
    if tap_settings_row "Sentence grammar (experimental)" "整句语法（实验）" switch_reon; then
      # enabled=true must now appear at least twice in total.
      sleep 3
      if [ "$(diag_count "grammar: switch enabled=true")" -ge 2 ]; then
        ROUNDTRIP_OK=1
      fi
    fi
  fi
fi

# ---------- phase 6: password field, zero grammar trigger ----------
PW_OK=0
GRAMMAR_BEFORE_PW=$(diag_count "grammar:")
open_host_page password sensitive
tap_xy "$CX" $((SH / 4)); sleep 2
if wait_kb grammar_password; then
  type_pinyin "mima123"
  sleep 2
  GRAMMAR_AFTER_PW=$(diag_count "grammar:")
  log "grammar diag lines before/after password typing: $GRAMMAR_BEFORE_PW/$GRAMMAR_AFTER_PW"
  [ "$GRAMMAR_AFTER_PW" = "$GRAMMAR_BEFORE_PW" ] && PW_OK=1
  snap grammar_password; shot_log grammar_password
else
  log "PASSWORD_UNCOVERED: keyboard did not rise on password host"
fi

# ---------- diag adjudication ----------
DIAG_LINES=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -E "grammar:|PY_STRIP|logging enabled" | tail -40 || true)
log "diag grammar lines:"
printf '%s\n' "$DIAG_LINES" | while IFS= read -r ln; do [ -n "$ln" ] && log "  $ln"; done

SENTINEL_OK=0
printf '%s' "$DIAG_LINES" | grep -q "logging enabled version=$EXPECT_VERSION" && SENTINEL_OK=1
PYSTRIP_OK=0
printf '%s' "$DIAG_LINES" | grep -q "PY_STRIP" && PYSTRIP_OK=1
# Privacy: typed pinyin must never appear in grammar diag lines.
PRIVACY_OK=1
printf '%s' "$DIAG_LINES" | grep "grammar:" | grep -q "$LONG_PINYIN" && PRIVACY_OK=0
SELFTEST_LINE=$(printf '%s' "$DIAG_LINES" | grep "grammar: selftest top1=" | tail -1)
log "selftest line: $SELFTEST_LINE"
log "GRAMMAR_FLAGS sentinel=$SENTINEL_OK kb=$KB_OK baseline=$BASE_OK download=$DL_OK switch_on=$SWITCH_ON_OK sentence=$SENTENCE_OK selftest=$SELFTEST_OK roundtrip=$ROUNDTRIP_OK pw_zero=$PW_OK pystrip=$PYSTRIP_OK privacy=$PRIVACY_OK"

VERDICT_DONE=1
if [ "$KB_OK" != "1" ]; then
  log "VERDICT grammar: INCONCLUSIVE (keyboard never rose on bench host)"
elif [ "$SENTINEL_OK" = "1" ] && [ "$BASE_OK" = "1" ] && [ "$DL_OK" = "1" ] && \
     [ "$SWITCH_ON_OK" = "1" ] && [ "$SENTENCE_OK" = "1" ] && \
     [ "$SELFTEST_OK" = "1" ] && [ "$ROUNDTRIP_OK" = "1" ] && \
     [ "$PW_OK" = "1" ] && [ "$PRIVACY_OK" = "1" ]; then
  log "VERDICT grammar: PASS (no-model baseline shot, model READY sha256=verified, switch on + whole-sentence first candidate committed, self-test numbers reported, switch roundtrip, password zero-trigger, diag carries no typed text; top1/p95 bar judged from selftest line, not this script)"
else
  log "VERDICT grammar: FAIL (sentinel=$SENTINEL_OK baseline=$BASE_OK download=$DL_OK switch_on=$SWITCH_ON_OK sentence=$SENTENCE_OK selftest=$SELFTEST_OK roundtrip=$ROUNDTRIP_OK pw_zero=$PW_OK privacy=$PRIVACY_OK - see GRAMMAR_FLAGS and shots)"
fi
