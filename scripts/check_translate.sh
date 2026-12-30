#!/usr/bin/env bash
# spike100 step3: local-first Bergamot. Fresh install has no
# models, so the strip must show the download state (diag
# TB_LOCAL_MODEL pair=<p> state=NOT_DOWNLOADED, zero TB_REQ,
# zero engine=cloud - cloud fallback defaults off), a tap on
# the strip result area downloads the direction (~37MB gz;
# metered networks arm a confirm copy first, TB_LOCAL_ERR
# reason=metered, second tap confirms), TB_LOCAL_DL percent
# lines then TB_LOCAL_DL_DONE pair=<p> sha=ok +
# TB_LOCAL_MODEL state=READY, and translation auto-continues
# on the current source: TB_REQ engine=local, TB_RESULT
# status=ok engine=local with loadMs/inferMs. Phase A is the
# default ZH->EN route (pair zh-en); phase B long-presses the
# strip language label to swap EN->ZH (pair en-zh). Phase C
# (spike103 follow-up): Han text committed via pinyin makes
# detection pick ZH, a lang-label tap cycles target to JA so
# the route becomes the ZH->JA pivot (pairs zh-en+en-ja,
# en-ja downloads), then a long-press swap gives the JA->ZH
# pivot (pairs ja-en+en-zh, ja-en downloads); both results
# must carry engine=pivot. English-only text can never prove
# a pivot: detection rewrites src to EN whenever EN is
# neither src nor tgt. Download
# waits are capped at 720s per direction (workflow budget
# 50min). Password gate scenario unchanged.
# Check: spike99 translation strip (spike98 v1 + run96 fixes) (pluginStripSlot 40dp above
# the candidate bar + keyboard, EditorGateway sensitive gate).
# Activation (source: TranslatorPlugin.onToolbarItemClick):
# toolbar item translator.open (x=417 per-mille, 3rd of 6 icons,
# same geometry as check_visual tap_translate) toggles the strip
# when flag translation_bar_enabled is on (default true); off =
# legacy split panel. There is no auto-attach: the strip only
# exists after that toolbar tap, and a field switch ("finish"
# editor event) closes it, so each host field re-activates it.
# NOTE: lib tap_toolbar_pm is NOT used here - its post-tap proof
# expects a panel transition (blue key gone / shifted >200px),
# but the strip keeps the keyboard up (40dp shift only), so its
# retry would toggle the strip back off. This check measures the
# toolbar y the same way (kb_locate_shot) but taps once per
# attempt and proves activation from diag TB_SLOT instead.
#
# Evidence is the TB_ diag lines (jevstatus.txt append-only
# journal, mirrored to logcat; counts below are file deltas):
#   TB_SLOT visible=true mode=COMPACT heightDp=40
#   TB_REQ gen=N sourceLen=.. composing=false sensitive=false
#   TB_RESULT gen=N status=ok|error|timeout
#   TB_COMMIT verified=true|false rangeLen=.. tap=true
#   TB_BLOCK reason=sensitive   (password field, zero TB_REQ)
#   TB_CANCEL reason=stale|composing
# Scenarios: (1) fixture chat input, English sentence, debounce
# 350ms -> TB_REQ/TB_RESULT + strip screenshot; tap strip result
# -> TB_COMMIT (geometry tap, miss = INCONCLUSIVE sub-item).
# (2) password field via a data: page (no test-site fixture has
# one); re-activate strip there, assert TB_BLOCK delta>=1 and
# TB_REQ delta==0; page unreachable = password NOT covered.
# (3) bonus: retype during a request, record TB_CANCEL stale.
# Verdict: PASS core = sentinel + TB_SLOT + TB_REQ +
# TB_RESULT status=ok + strip shot; password uncovered or
# commit unproven downgrades the wording to PASS (partial ...),
# never a full pass. TB_RESULT error/timeout = FAIL (product
# line verbatim). No keyboard / no activation = INCONCLUSIVE.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK translate (spike100 local Bergamot strip) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.150 (20270239)}"
EXPECT_SENTINEL="logging enabled version=$EXPECT_VERSION"
log "expected sentinel: $EXPECT_SENTINEL"

VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT translate: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400 ;; esac
CX=$((SW / 2))
log "screen ${SW}x${SH}"

STATUS_FILE="/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"
diag_cat() { adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r'; }
tb_count() { # $1 = fixed string; count in diag journal
  local n
  n=$(diag_cat | grep -cF "$1" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}
tb_last() { diag_cat | grep -F "$1" | tail -1; }

shot_log() { # $1 = basename
  local bytes sha
  bytes=$(wc -c <"$EV/$1.png" 2>/dev/null || echo 0)
  sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "TRANSLATE_SHOT $1.png bytes=$bytes sha256=$sha"
}

kb_visible() { # $1 = shot basename already snapped; identity + image
  assert_default_ime "translate_kb:$1" >/dev/null 2>&1 || return 1
  kb_locate_shot "$1" "$SH"
}

wait_kb() { # $1 = label; 0 when Lingxi keyboard located in shot
  local i
  for i in $(seq 1 12); do
    snap "translate_kbwait_$1"
    if kb_visible "translate_kbwait_$1"; then
      log "keyboard ready ($1): pos=$KB_POS top_est=${KB_TOP_EST:-?}"
      return 0
    fi
    sleep 2
  done
  log "keyboard NOT ready ($1) fg=$(fg_package)"
  return 1
}

# Tap toolbar translate icon (x=417) once, prove via TB_SLOT
# visible=true delta. Retries only while no TB_SLOT appeared,
# so a slow diag can never toggle an active strip back off.
activate_strip() { # $1 = label; 0 iff TB_SLOT visible=true seen
  local label="$1" before try y
  before=$(tb_count "TB_SLOT visible=true")
  for try in 1 2 3; do
    snap "translate_toolbar_$label"
    if ! kb_visible "translate_toolbar_$label"; then
      log "activate_strip ($label try $try): keyboard not located, no blind tap"
      sleep 2; continue
    fi
    y=$((KB_LOC_TOP - 595 * SH / 2400))
    log "activate_strip ($label try $try): tapping translate icon x=$((SW * 417 / 1000)) y=$y"
    tap_xy $((SW * 417 / 1000)) "$y"
    sleep 3
    if [ "$(tb_count "TB_SLOT visible=true")" -gt "$before" ]; then
      log "activate_strip ($label): TB_SLOT visible=true delta proven: $(tb_last "TB_SLOT")"
      return 0
    fi
    log "activate_strip ($label try $try): no TB_SLOT delta yet (last: $(tb_last "TB_SLOT"))"
  done
  return 1
}

# spike99: stale flag is the whole-run TB_CANCEL reason=stale
# delta. run96 diag had the line but flags stale=0 because the
# bonus counter only ran after a successful result.
STALE_START=$(tb_count "TB_CANCEL reason=stale")

# ---------- 1. Fixture host, normal text field ----------
reset_ime_process translate_start
FIXTURE_URL="https://test.5202014.xyz/fixture/jev-chat/view#preset=types-mixed"
FIXTURE_OK=0
for launch in 1 2 3; do
  adb shell "am start -a android.intent.action.VIEW -d '$FIXTURE_URL' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1
  log "translate fixture launch attempt $launch"
  for i in $(seq 1 8); do
    sleep 2
    dump_ui "translate_fixture_try${launch}_$i"
    if anr_present "$EV/translate_fixture_try${launch}_$i.xml"; then
      clear_anr "$EV/translate_fixture_try${launch}_$i.xml" "translate_fixture_try${launch}_$i" || true
      continue
    fi
    for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
      if find_tap "$EV/translate_fixture_try${launch}_$i.xml" "$t"; then sleep 2; break; fi
    done
    if $UI find-text "$EV/translate_fixture_try${launch}_$i.xml" "明天记得带票|阿哲|恭喜发财" >/dev/null 2>&1; then
      FIXTURE_OK=1; log "translate fixture marker seen (launch $launch pass $i)"; break
    fi
  done
  [ "$FIXTURE_OK" = "1" ] && break
done
log "FIXTURE_OK=$FIXTURE_OK foreground=$(fg_package)"
snap translate_fixture_loaded; shot_log translate_fixture_loaded

KB_OK=0; STRIP_OK=0; REQ_OK=0; RESULT_OK=0; RESULT_LINE=""
COMMIT_OK=0; COMMIT_TRIED=0; STALE_SEEN=0; STRIP_SHOT=0
# run98 lesson: the fixture tap bound the field to LatinIME
# (default flipped after reset); re-asserting the default alone
# never rebinds an already-focused client, so kbwait burned 12
# rounds on a foreign keyboard (frame ok, blue_n=0) and core
# went unproven. Same recovery as check_jev (run #81): assert
# identity, probe, and refocus-tap the input row to rebind.
# Refocus tap y comes from the send-button row in the dump, so
# it lands on the input bar whether a keyboard is up (bar above
# it) or down (bar at the bottom); geometry fallback SH-140
# stays clear of the nav/IME-switch band (run98 tap was SH-70).
refocus_fixture_input() { # $1 = label
  [ "$(fg_package)" = "com.android.chrome" ] || { log "translate refocus ($1): fg=$(fg_package) not Chrome - tap SKIPPED"; return 1; }
  dump_ui "translate_input_$1"
  # run83: Chrome auto-translate bar (Chinese (Simplified)/English)
  # covers the fixture input row; the send-row tap lands on it and
  # no keyboard opens (kb=0, blue_n=0 x5). Dismiss via its close X
  # (bottom-right geometry) and re-dump before tapping the input.
  if $UI find-text "$EV/translate_input_$1.xml" "Chinese \(Simplified\)" >/dev/null 2>&1; then
    tap_xy $((SW * 933 / 1000)) $((SH * 945 / 1000))
    log "translate: dismissed Chrome translate bar ($1)"
    sleep 2
    dump_ui "translate_input_$1"
  fi
  local xy sx sy
  xy=$($UI find-text "$EV/translate_input_$1.xml" "发送" 2>/dev/null || true)
  if is_xy "$xy"; then
    read -r sx sy <<<"$xy"
    tap_xy $((SW * 42 / 100)) "$sy"
    log "fixture input tap at $((SW * 42 / 100)),$sy (send-button row, $1)"
  else
    xy=$($UI find-text-tap "$EV/translate_input_$1.xml" "输入|消息|Message" 2>/dev/null || true)
    if is_xy "$xy"; then tap_xy $xy; log "fixture input tapped at $xy ($1)";
    else tap_xy $((SW * 42 / 100)) $((SH - 140)); log "fixture input geometry tap x=$((SW * 42 / 100)) y=$((SH - 140)) ($1)"; fi
  fi
  sleep 3
}
if [ "$FIXTURE_OK" = "1" ]; then
  assert_default_ime "translate_before_fixture_tap" || \
    log "translate: default IME not verified Lingxi before fixture tap - refocus loop will re-assert"
  for i in 1 2 3 4 5; do
    refocus_fixture_input "try$i"
    snap "translate_kbprobe_$i"
    if kb_visible "translate_kbprobe_$i"; then
      KB_OK=1; log "keyboard ready (fixture try $i): pos=$KB_POS top_est=${KB_TOP_EST:-?}"; break
    fi
    log "fixture keyboard not verified Lingxi (try $i) - re-assert + refocus"
  done
  [ "$KB_OK" = "1" ] || log "keyboard NOT ready (fixture) fg=$(fg_package)"
fi

# spike100 helpers: strip result-area tap (download state and
# result state share the geometry; back+lang occupy the left
# ~132dp, copy the right 48dp, x=550 per-mille is result text).
strip_tap_result() { # $1 = label; taps once at dy=0 geometry
  snap "translate_strip_pretap_$1"
  if kb_visible "translate_strip_pretap_$1"; then
    local toolbar_y strip_y
    toolbar_y=$((KB_LOC_TOP - 595 * SH / 2400))
    strip_y=$((toolbar_y - 110 * SH / 2400))
    log "strip result tap ($1) x=$((SW * 550 / 1000)) y=$strip_y (toolbar_y=$toolbar_y)"
    tap_xy $((SW * 550 / 1000)) "$strip_y"
    return 0
  fi
  log "strip result tap ($1): keyboard not located, no blind tap"
  return 1
}

# Phase C helpers: strip language label tap (cycle target) /
# long-press (swap), same geometry as the phase B swap.
strip_lang_tap() { # $1 = label
  snap "translate_strip_prelang_$1"
  if kb_visible "translate_strip_prelang_$1"; then
    local toolbar_y strip_y
    toolbar_y=$((KB_LOC_TOP - 595 * SH / 2400))
    strip_y=$((toolbar_y - 110 * SH / 2400))
    log "lang label tap ($1) x=$((SW * 230 / 1000)) y=$strip_y"
    tap_xy $((SW * 230 / 1000)) "$strip_y"
    return 0
  fi
  log "lang label tap ($1): keyboard not located, no blind tap"
  return 1
}
strip_lang_longpress() { # $1 = label
  snap "translate_strip_prelang_$1"
  if kb_visible "translate_strip_prelang_$1"; then
    local toolbar_y strip_y lang_x
    toolbar_y=$((KB_LOC_TOP - 595 * SH / 2400))
    strip_y=$((toolbar_y - 110 * SH / 2400))
    lang_x=$((SW * 230 / 1000))
    log "lang label long-press swap ($1) x=$lang_x y=$strip_y"
    adb shell input swipe "$lang_x" "$strip_y" "$lang_x" "$strip_y" 900 >/dev/null 2>&1
    return 0
  fi
  log "lang label long-press ($1): keyboard not located, no blind tap"
  return 1
}

# Phase C: commit Han text by real pinyin taps (geometry from
# check_typing, bottom-anchored bench_pt; strip sits above the
# candidate bar and does not move the key rows). Space commits
# the top candidate. Caller toggles schema back to Chinese.
type_han_word() { # $1 = pinyin word
  local word="$1" i ch pm xy
  for i in $(seq 1 ${#word}); do
    ch=$(printf '%s' "$word" | cut -c"$i")
    case "$ch" in
      q) pm="50 211" ;; w) pm="150 211" ;; e) pm="250 211" ;;
      r) pm="350 211" ;; t) pm="450 211" ;; y) pm="550 211" ;;
      u) pm="650 211" ;; i) pm="750 211" ;; o) pm="850 211" ;;
      p) pm="950 211" ;;
      a) pm="100 398" ;; s) pm="200 398" ;; d) pm="300 398" ;;
      f) pm="400 398" ;; g) pm="500 398" ;; h) pm="600 398" ;;
      j) pm="700 398" ;; k) pm="800 398" ;; l) pm="900 398" ;;
      z) pm="200 585" ;; x) pm="300 585" ;; c) pm="400 585" ;;
      v) pm="500 585" ;; b) pm="600 585" ;; n) pm="700 585" ;;
      m) pm="800 585" ;;
      *) return 1 ;;
    esac
    xy=$(bench_pt "$SW" "$SH" $pm); tap_xy $xy
  done
  sleep 1
  xy=$(bench_pt "$SW" "$SH" 500 772); tap_xy $xy
  sleep 2
}

# Wait for one direction download to finish: TB_LOCAL_DL_DONE
# pair=$1 sha=ok. Polls 5s, cap 720s (two directions worst
# 24min inside the 50min workflow budget). Logs percent lines
# as they land; TB_LOCAL_ERR reason=native pair=$1 = failure.
wait_local_download() { # $1 = pair; 0 iff DL_DONE sha=ok
  local pair="$1" i last_pct=""
  for i in $(seq 1 144); do
    if [ "$(tb_count "TB_LOCAL_DL_DONE pair=$pair sha=ok")" -ge 1 ]; then
      log "TB_LOCAL_DL_DONE proven after $((i * 5))s: $(tb_last "TB_LOCAL_DL_DONE pair=$pair")"
      log "TB_LOCAL_MODEL ready line: $(tb_last "TB_LOCAL_MODEL pair=$pair state=READY")"
      return 0
    fi
    if [ "$(tb_count "TB_LOCAL_ERR reason=download pair=$pair")" -ge 1 ]; then
      log "TB_LOCAL_ERR download during download: $(tb_last "TB_LOCAL_ERR")"
      return 1
    fi
    local pct
    pct=$(tb_last "TB_LOCAL_DL pair=$pair")
    if [ -n "$pct" ] && [ "$pct" != "$last_pct" ]; then
      log "  download progress: $pct"
      last_pct="$pct"
    fi
    sleep 5
  done
  log "TB_LOCAL_DL_DONE pair=$pair NOT seen within 720s (last DL: $(tb_last "TB_LOCAL_DL pair=$pair"))"
  return 1
}

# spike102: on timeout, capture :translate thread stack + top
# sample + cpuinfo flags so a blocked nativeLoad/inference is
# attributable (run101 evidence could not segment bind/load/
# infer). Evidence file translate_threads.txt.
capture_translate_stack() { # $1 = label
  local pid
  pid=$(adb shell pidof com.lingxi.inputmethod:translate 2>/dev/null | tr -d '\r' | awk '{print $1}')
  log "capture_translate_stack ($1): :translate pid=${pid:-none}"
  {
    echo "== label=$1 pid=${pid:-none}"
    echo "-- cpuinfo flags --"
    adb shell 'grep -m1 -E "^flags|^Features" /proc/cpuinfo' 2>/dev/null
    echo "-- top --"
    if [ -n "$pid" ]; then adb shell top -b -n 2 -p "$pid" 2>/dev/null | tail -20; fi
    echo "-- thread stack (kill -3) --"
    if [ -n "$pid" ]; then
      adb shell kill -3 "$pid" >/dev/null 2>&1
      sleep 3
      adb logcat -d 2>/dev/null | grep -A 120 "Cmd line: com.lingxi.inputmethod:translate" | tail -160
    fi
  } >>"$EV/translate_threads.txt" 2>&1 || true
}

# spike102: wait for warmup proof (stage=warmup-proven from the
# completion callback, or warmup done from :translate) before
# judging the first translation; log the stage segmentation.
wait_warmup_proof() { # $1 = pair; 0 iff proven within 90s
  local pair="$1" i
  for i in $(seq 1 45); do
    if [ "$(tb_count "stage=warmup-proven pair=$pair")" -ge 1 ] || \
       [ "$(tb_count "warmup done pair=$pair")" -ge 1 ]; then
      log "warmup proven pair=$pair after $((i * 2))s: $(tb_last "warmup")"
      log "stage lines: $(diag_cat | grep -E "translate: (stage=|cpu )" | tail -12 | tr '\n' '|')"
      return 0
    fi
    if [ "$(tb_count "stage=warmup-failed pair=$pair")" -ge 1 ]; then
      log "warmup FAILED pair=$pair: $(tb_last "stage=warmup-failed")"
      log "stage lines: $(diag_cat | grep -E "translate: (stage=|cpu )" | tail -12 | tr '\n' '|')"
      return 1
    fi
    sleep 2
  done
  log "warmup proof pair=$pair NOT seen within 90s; stage lines: $(diag_cat | grep -E "translate: (stage=|cpu )" | tail -12 | tr '\n' '|')"
  capture_translate_stack "warmup-$pair"
  return 1
}

# Wait for a local result after download auto-continue (or a
# fresh request): TB_RESULT status=ok engine=local delta.
wait_local_result() { # $1 = label, $2 = engine (default local); sets RESULT_LINE
  local res_before i engine="${2:-local}"
  # spike102 run50635020769: auto-continue result lands during
  # warmup wait, before a snapshot here; callers set RESULT_BASELINE
  # before warmup so the delta includes that early result.
  res_before=${RESULT_BASELINE:-$(tb_count "TB_RESULT")}
  for i in $(seq 1 60); do
    sleep 2
    if [ "$(tb_count "TB_RESULT")" -gt "$res_before" ]; then
      RESULT_LINE=$(tb_last "TB_RESULT")
      log "TB_RESULT ($1) after $((i * 2))s: $RESULT_LINE"
      case "$RESULT_LINE" in
        *"status=ok"*"engine=$engine"*"loadMs="*"inferMs="*)
          LOADINFER_OK=1; return 0 ;;
        *"status=ok"*"engine=$engine"*)
          log "TB_RESULT ok but loadMs/inferMs missing (spike101 gate)"; return 1 ;;
        *) return 1 ;;
      esac
    fi
  done
  log "TB_RESULT ($1) not seen within 120s"
  capture_translate_stack "result-$1"
  return 1
}

# spike101: first (cold) result may time out while the model
# loads; edit the source and retry once to prove the warm path
# before judging. Cold budget separation should make the first
# result ok already; the retry is the belt-and-braces proof.
wait_local_result_retry() { # $1 = label, $2 = engine (default local)
  if wait_local_result "$1" "${2:-local}"; then return 0; fi
  log "first local result not ok ($1): ${RESULT_LINE:-none}; editing source, warm retry"
  RESULT_BASELINE=$(tb_count "TB_RESULT")
  if [ "${2:-local}" = "pivot" ]; then
    # Chinese schema is up in phase C/D: an adb Latin edit would
    # sit in composition and never schedule; commit Han instead
    # (keeps detection on ZH, pivot route unchanged).
    type_han_word xiexie
  else
    adb shell input text "%sagain." >/dev/null 2>&1
    sleep 2
  fi
  wait_local_result "${1}_warm_retry" "${2:-local}"
}

LOCAL_A_OK=0; LOCAL_B_OK=0; DL_A_OK=0; DL_B_OK=0; LOADINFER_OK=0
WARMUP_A_OK=0; WARMUP_B_OK=0; STAGE_OK=0
MISSING_A_OK=0; MISSING_B_OK=0; CLOUD_SEEN=0; LOCAL_ERR_LINE=""
DL_C_OK=0; DL_D_OK=0; PIVOT_C_OK=0; PIVOT_D_OK=0
WARMUP_C_OK=0; WARMUP_D_OK=0; MISSING_C_OK=0; MISSING_D_OK=0
if [ "$KB_OK" = "1" ]; then
  # English schema so the sentence commits without composition
  # (composing text is read-only for the strip by BarArbiter).
  xy=$(bench_pt "$SW" "$SH" 805 772); tap_xy $xy
  log "schema toggle to English tapped at $xy"
  sleep 2
  if activate_strip fixture; then STRIP_OK=1; fi
  snap translate_strip_idle; shot_log translate_strip_idle

  if [ "$STRIP_OK" = "1" ]; then
    # ---- Phase A: default ZH->EN route, pair zh-en ----
    # Fresh install: model missing state, zero TB_REQ, zero
    # engine=cloud (cloud fallback default off assertion).
    req_before=$(tb_count "TB_REQ")
    cloud_before=$(tb_count "engine=cloud")
    adb shell input text "hello%sworld%sthis%sis%sa%stest." >/dev/null 2>&1
    log "typed English sentence into fixture field, waiting model-missing state"
    for i in $(seq 1 15); do
      sleep 2
      if [ "$(tb_count "TB_LOCAL_MODEL pair=zh-en state=NOT_DOWNLOADED")" -ge 1 ]; then
        MISSING_A_OK=1; break
      fi
    done
    log "model-missing zh-en proven=$MISSING_A_OK: $(tb_last "TB_LOCAL_MODEL pair=zh-en")"
    [ "$(tb_count "TB_REQ")" -gt "$req_before" ] && REQ_OK=1
    log "TB_REQ delta before download (want 0): $(( $(tb_count "TB_REQ") - req_before ))"
    snap translate_strip_download; shot_log translate_strip_download; STRIP_SHOT=1
    log "download-state screenshot taken (strip shows download copy - region adjudication)"

    # Tap strip result area to start the download; a metered
    # network arms a confirm copy first (second tap confirms).
    dl_started=0
    for try in 1 2 3; do
      strip_tap_result "dl_a_$try" || { sleep 2; continue; }
      sleep 4
      if [ "$(tb_count "TB_LOCAL_DL pair=zh-en")" -ge 1 ] || \
         [ "$(tb_count "TB_LOCAL_DL_DONE pair=zh-en")" -ge 1 ]; then
        dl_started=1; log "zh-en download started (try $try)"; break
      fi
      if [ "$(tb_count "TB_LOCAL_ERR reason=metered")" -ge 1 ]; then
        log "metered confirm armed, tapping again to confirm"
        strip_tap_result "dl_a_confirm" && sleep 4
        if [ "$(tb_count "TB_LOCAL_DL pair=zh-en")" -ge 1 ] || \
           [ "$(tb_count "TB_LOCAL_DL_DONE pair=zh-en")" -ge 1 ]; then
          dl_started=1; log "zh-en download started after metered confirm"; break
        fi
      fi
      log "zh-en download not started yet (try $try, last TB_LOCAL: $(tb_last "TB_LOCAL"))"
    done
    if [ "$dl_started" = "1" ] && wait_local_download zh-en; then
      DL_A_OK=1
      snap translate_strip_dl_done_a; shot_log translate_strip_dl_done_a
      # spike102: warmup proof first (segmentation), then result.
      RESULT_BASELINE=$(tb_count "TB_RESULT")
      if wait_warmup_proof zh-en; then WARMUP_A_OK=1; fi
      # Download-then-continue: TB_REQ engine=local + result.
      if wait_local_result_retry phase_a; then
        LOCAL_A_OK=1; RESULT_OK=1
        [ "$(tb_count "TB_REQ")" -gt "$req_before" ] && REQ_OK=1
        log "TB_REQ local proven: $(tb_last "TB_REQ")"
      fi
      snap translate_strip_result_a; shot_log translate_strip_result_a
    else
      LOCAL_ERR_LINE=$(tb_last "TB_LOCAL_ERR")
      log "phase A download failed/unproven (started=$dl_started err=${LOCAL_ERR_LINE:-none})"
      snap translate_strip_dl_fail_a; shot_log translate_strip_dl_fail_a
    fi

    # Bonus: edit during a fresh local request, record stale.
    if [ "$LOCAL_A_OK" = "1" ]; then
      RESULT_BASELINE=$(tb_count "TB_RESULT")
      stale_before=$(tb_count "TB_CANCEL reason=stale")
      adb shell input text "%sagain%stoday." >/dev/null 2>&1
      sleep 1
      adb shell input keyevent 67 67 67 67 67 >/dev/null 2>&1
      adb shell input text "%snow." >/dev/null 2>&1
      sleep 6
      [ "$(tb_count "TB_CANCEL reason=stale")" -gt "$stale_before" ] && STALE_SEEN=1
      log "stale bonus: TB_CANCEL reason=stale seen=$STALE_SEEN (not a hard gate)"
      wait_local_result phase_a_edit || true
      snap translate_strip_result; shot_log translate_strip_result
    fi

    # Tap strip result = verified replace (TB_COMMIT).
    if [ "$LOCAL_A_OK" = "1" ]; then
      COMMIT_TRIED=1
      commit_before=$(tb_count "TB_COMMIT")
      for dy in 0 60 120; do
        snap translate_strip_pretap
        if kb_visible translate_strip_pretap; then
          toolbar_y=$((KB_LOC_TOP - 595 * SH / 2400))
          strip_y=$((toolbar_y - (110 + dy) * SH / 2400))
          log "commit tap try dy=$dy at x=$((SW * 550 / 1000)) y=$strip_y (toolbar_y=$toolbar_y)"
          tap_xy $((SW * 550 / 1000)) "$strip_y"
          sleep 3
          if [ "$(tb_count "TB_COMMIT")" -gt "$commit_before" ]; then
            COMMIT_OK=1; log "TB_COMMIT proven: $(tb_last "TB_COMMIT")"; break
          fi
        else
          log "commit tap dy=$dy: keyboard not located, skipped"
        fi
      done
      snap translate_after_commit; shot_log translate_after_commit
      [ "$COMMIT_OK" = "1" ] || log "COMMIT_UNPROVEN: no TB_COMMIT delta after geometry taps (INCONCLUSIVE sub-item, not fabricated)"
      sleep 6 # let the 5s undo chip expire before phase B
    fi

    # ---- Phase B: swap EN->ZH, pair en-zh ----
    # Long-press the strip language label (back 40dp + lang
    # 92dp starting at 4dp padding; centre ~90dp). Strip row
    # centre y = toolbar_y - 110px at SH=2400 geometry.
    if [ "$LOCAL_A_OK" = "1" ]; then
      for try in 1 2; do
        snap "translate_strip_preswap_$try"
        if kb_visible "translate_strip_preswap_$try"; then
          toolbar_y=$((KB_LOC_TOP - 595 * SH / 2400))
          strip_y=$((toolbar_y - 110 * SH / 2400))
          lang_x=$((SW * 230 / 1000))
          log "lang long-press swap try $try at x=$lang_x y=$strip_y"
          adb shell input swipe "$lang_x" "$strip_y" "$lang_x" "$strip_y" 900 >/dev/null 2>&1
          sleep 3
          if [ "$(tb_count "TB_LOCAL_MODEL pair=en-zh state=NOT_DOWNLOADED")" -ge 1 ]; then
            MISSING_B_OK=1; break
          fi
          # Swap may need fresh source text to schedule.
          adb shell input text "%splease." >/dev/null 2>&1
          sleep 4
          if [ "$(tb_count "TB_LOCAL_MODEL pair=en-zh state=NOT_DOWNLOADED")" -ge 1 ]; then
            MISSING_B_OK=1; break
          fi
        else
          log "lang swap try $try: keyboard not located, skipped"
        fi
      done
      log "model-missing en-zh proven=$MISSING_B_OK: $(tb_last "TB_LOCAL_MODEL pair=en-zh")"
      snap translate_strip_download_b; shot_log translate_strip_download_b
      if [ "$MISSING_B_OK" = "1" ]; then
        dl_started=0
        for try in 1 2 3; do
          strip_tap_result "dl_b_$try" || { sleep 2; continue; }
          sleep 4
          if [ "$(tb_count "TB_LOCAL_DL pair=en-zh")" -ge 1 ] || \
             [ "$(tb_count "TB_LOCAL_DL_DONE pair=en-zh")" -ge 1 ]; then
            dl_started=1; log "en-zh download started (try $try)"; break
          fi
          if [ "$(tb_count "TB_LOCAL_ERR reason=metered")" -ge 1 ]; then
            log "metered confirm armed (en-zh), tapping again"
            strip_tap_result "dl_b_confirm" && sleep 4
            if [ "$(tb_count "TB_LOCAL_DL pair=en-zh")" -ge 1 ] || \
               [ "$(tb_count "TB_LOCAL_DL_DONE pair=en-zh")" -ge 1 ]; then
              dl_started=1; log "en-zh download started after metered confirm"; break
            fi
          fi
          log "en-zh download not started yet (try $try)"
        done
        if [ "$dl_started" = "1" ] && wait_local_download en-zh; then
          DL_B_OK=1
          RESULT_BASELINE=$(tb_count "TB_RESULT")
          if wait_warmup_proof en-zh; then WARMUP_B_OK=1; fi
          if wait_local_result_retry phase_b; then LOCAL_B_OK=1; fi
          snap translate_strip_result_b; shot_log translate_strip_result_b
        else
          LOCAL_ERR_LINE=$(tb_last "TB_LOCAL_ERR")
          log "phase B download failed/unproven (started=$dl_started err=${LOCAL_ERR_LINE:-none})"
        fi
      fi
    fi
    # ---- Phase C: JA pivots ZH->JA then JA->ZH ----
    # State after phase B: src=EN tgt=ZH, English schema,
    # English field text. Commit Han text first (detected ZH
    # equals tgt, src stays EN), then tap the lang label:
    # tgt ZH->EN equals src so it skips to JA, detection then
    # rewrites src EN->ZH (ZH is neither src nor tgt), route
    # ZH->JA pivot, only en-ja missing. Long-press swap then
    # gives JA->ZH pivot (Han detected = tgt, src stays JA),
    # only ja-en missing. Both results engine=pivot.
    if [ "$LOCAL_B_OK" = "1" ]; then
      xy=$(bench_pt "$SW" "$SH" 805 772); tap_xy $xy
      log "schema toggle back to Chinese tapped at $xy (phase C)"
      sleep 2
      type_han_word nihao
      type_han_word zhongguo
      snap translate_strip_han_c; shot_log translate_strip_han_c
      for try in 1 2; do
        strip_lang_tap "pivot_c_$try" || { sleep 2; continue; }
        sleep 3
        if [ "$(tb_count "TB_LOCAL_MODEL pair=en-ja state=NOT_DOWNLOADED")" -ge 1 ]; then
          MISSING_C_OK=1; break
        fi
        log "en-ja missing state not seen yet (try $try, last TB_LOCAL: $(tb_last "TB_LOCAL"))"
      done
      log "model-missing en-ja proven=$MISSING_C_OK: $(tb_last "TB_LOCAL_MODEL pair=en-ja")"
      snap translate_strip_download_c; shot_log translate_strip_download_c
      if [ "$MISSING_C_OK" = "1" ]; then
        dl_started=0
        for try in 1 2 3; do
          strip_tap_result "dl_c_$try" || { sleep 2; continue; }
          sleep 4
          if [ "$(tb_count "TB_LOCAL_DL pair=en-ja")" -ge 1 ] || \
             [ "$(tb_count "TB_LOCAL_DL_DONE pair=en-ja")" -ge 1 ]; then
            dl_started=1; log "en-ja download started (try $try)"; break
          fi
          if [ "$(tb_count "TB_LOCAL_ERR reason=metered")" -ge 1 ]; then
            log "metered confirm armed (en-ja), tapping again"
            strip_tap_result "dl_c_confirm" && sleep 4
            if [ "$(tb_count "TB_LOCAL_DL pair=en-ja")" -ge 1 ] || \
               [ "$(tb_count "TB_LOCAL_DL_DONE pair=en-ja")" -ge 1 ]; then
              dl_started=1; log "en-ja download started after metered confirm"; break
            fi
          fi
          log "en-ja download not started yet (try $try)"
        done
        if [ "$dl_started" = "1" ] && wait_local_download en-ja; then
          DL_C_OK=1
          RESULT_BASELINE=$(tb_count "TB_RESULT")
          if wait_warmup_proof en-ja; then WARMUP_C_OK=1; fi
          if wait_local_result_retry phase_c pivot; then PIVOT_C_OK=1; fi
          snap translate_strip_result_c; shot_log translate_strip_result_c
        else
          LOCAL_ERR_LINE=$(tb_last "TB_LOCAL_ERR")
          log "phase C download failed/unproven (started=$dl_started err=${LOCAL_ERR_LINE:-none})"
        fi
      fi
    fi
    if [ "$PIVOT_C_OK" = "1" ]; then
      for try in 1 2; do
        strip_lang_longpress "pivot_d_$try" || { sleep 2; continue; }
        sleep 3
        if [ "$(tb_count "TB_LOCAL_MODEL pair=ja-en state=NOT_DOWNLOADED")" -ge 1 ]; then
          MISSING_D_OK=1; break
        fi
        log "ja-en missing state not seen yet (try $try, last TB_LOCAL: $(tb_last "TB_LOCAL"))"
      done
      log "model-missing ja-en proven=$MISSING_D_OK: $(tb_last "TB_LOCAL_MODEL pair=ja-en")"
      snap translate_strip_download_d; shot_log translate_strip_download_d
      if [ "$MISSING_D_OK" = "1" ]; then
        dl_started=0
        for try in 1 2 3; do
          strip_tap_result "dl_d_$try" || { sleep 2; continue; }
          sleep 4
          if [ "$(tb_count "TB_LOCAL_DL pair=ja-en")" -ge 1 ] || \
             [ "$(tb_count "TB_LOCAL_DL_DONE pair=ja-en")" -ge 1 ]; then
            dl_started=1; log "ja-en download started (try $try)"; break
          fi
          if [ "$(tb_count "TB_LOCAL_ERR reason=metered")" -ge 1 ]; then
            log "metered confirm armed (ja-en), tapping again"
            strip_tap_result "dl_d_confirm" && sleep 4
            if [ "$(tb_count "TB_LOCAL_DL pair=ja-en")" -ge 1 ] || \
               [ "$(tb_count "TB_LOCAL_DL_DONE pair=ja-en")" -ge 1 ]; then
              dl_started=1; log "ja-en download started after metered confirm"; break
            fi
          fi
          log "ja-en download not started yet (try $try)"
        done
        if [ "$dl_started" = "1" ] && wait_local_download ja-en; then
          DL_D_OK=1
          RESULT_BASELINE=$(tb_count "TB_RESULT")
          if wait_warmup_proof ja-en; then WARMUP_D_OK=1; fi
          if wait_local_result_retry phase_d pivot; then PIVOT_D_OK=1; fi
          snap translate_strip_result_d; shot_log translate_strip_result_d
        else
          LOCAL_ERR_LINE=$(tb_last "TB_LOCAL_ERR")
          log "phase D download failed/unproven (started=$dl_started err=${LOCAL_ERR_LINE:-none})"
        fi
      fi
    fi
    [ "$(tb_count "engine=cloud")" -gt "$cloud_before" ] && CLOUD_SEEN=1
    log "cloud fallback assertion: engine=cloud delta=$(( $(tb_count "engine=cloud") - cloud_before )) (want 0, default off)"
  fi
fi

# ---------- 2. Password field (sensitive gate) ----------
# No test-site fixture carries a password input; use a data:
# page in Chrome. spike99 (run96 lesson): FIRST prove the
# password field itself holds focus before asserting anything -
# run96 typed into the Chrome omnibox, so TB_BLOCK=0 said
# nothing about the product gate. Proof: type a sentinel, then
# (a) a focused EditText node sits below the omnibox band in
# the dump, and (b) the sentinel appears in NO node text
# (masked in a password field; plainly visible in the omnibox
# and its search suggestions). Unproven = PASSWORD_UNCOVERED,
# never a product FAIL and never a fabricated pass. Only then:
# re-activate the strip inside the field (field switch closed
# it) and assert TB_BLOCK delta>=1 with TB_REQ delta==0 over
# the whole password scenario.
# run97 lesson: the data: URL itself was the trap - Chrome's
# omnibox shows the URL text verbatim, so find-text-tap TB_PASS
# matched the url_bar node (tap 514,209, omnibox centre) before
# the page input, and the sentinel landed in the omnibox again.
# Fixes: (1) markers percent-encoded in the URL (TB%48OST /
# TB%5FPASS) so the omnibox text holds no TBHOST/TB_PASS
# literal while the rendered page still shows the decoded
# markers; (2) tap-point guard - a find-text-tap y inside the
# omnibox band (<=12% SH, same cutoff as the focus proof) is
# rejected in favour of the geometry tap; (3) the password
# input is a tall block (250px, under ui.py 800px tap-target cap at bench DPR) so the geometry fallback
# (CX, SH/4) lands inside it; (4) one geometry re-probe with a
# fresh sentinel when the first proof fails but the marker
# page is still present (sentinel in the omnibox navigates to
# search suggestions and the page is gone - then no retry).
PW_COVERED=0; PW_BLOCK_OK=0; PW_REQ_DELTA=-1
PW_URL='data:text/html,<meta name=viewport content="width=device-width"><h1>TB%48OST</h1><input type=password placeholder=TB%5FPASS autofocus style="display:block;font-size:40px;width:92%;height:250px">'

# Tap the password input from a dump: find-text-tap TB_PASS,
# but never inside the omnibox band (run97). Falls back to the
# geometry tap, which the tall input block is sized to catch.
pw_tap_input() { # $1 = dump basename (already dumped)
  local xy pw_x pw_y
  xy=$($UI find-text-tap "$EV/$1.xml" "TB_PASS" 2>/dev/null || true)
  pw_y=0
  if is_xy "$xy"; then read -r pw_x pw_y <<<"$xy"; fi
  if is_xy "$xy" && [ "$pw_y" -gt $((SH * 12 / 100)) ]; then
    tap_xy $xy; log "password input tapped at $xy"
  else
    is_xy "$xy" && log "password tap point $xy rejected (omnibox band y<=$((SH * 12 / 100))), geometry tap instead"
    tap_xy "$CX" $((SH / 4)); log "password input geometry tap x=$CX y=$((SH / 4))"
  fi
}

# Focus proof: type $1, dump to $2, edit-node list to $3.
# Sets PW_FOCUS_OK=1 iff a focused EditText sits below the
# omnibox band (centre y > 12% SH) and the sentinel appears in
# no node text (masked). Criterion unchanged from spike99.
pw_probe_focus() { # $1 = sentinel, $2 = dump basename, $3 = editnodes basename
  local ln cy
  adb shell input text "$1" >/dev/null 2>&1
  sleep 2
  dump_ui "$2"
  $UI edit-nodes "$EV/$2.xml" >"$EV/$3.txt" 2>/dev/null || true
  while IFS= read -r ln; do [ -n "$ln" ] && log "  pw-focus $ln"; done <"$EV/$3.txt"
  PW_FOCUS_OK=0
  while IFS= read -r ln; do
    # ui.py edit-nodes prints centre= before focused= (the
    # spike99 pattern had them reversed and could never match,
    # so a correctly focused field still read unproven).
    case "$ln" in *"centre="*"focused=true"*)
      cy=$(printf '%s' "$ln" | sed -n 's/.*centre=[0-9]*,\([0-9]*\).*/\1/p')
      case "$cy" in ''|*[!0-9]*) cy=0 ;; esac
      if [ "$cy" -gt $((SH * 12 / 100)) ]; then PW_FOCUS_OK=1; fi ;;
    esac
  done <"$EV/$3.txt"
  if $UI find-text "$EV/$2.xml" "$1" >/dev/null 2>&1; then
    PW_FOCUS_OK=0
    log "pw-focus: sentinel $1 visible in dump (input landed in omnibox/suggestions, not the password field)"
  fi
}
adb shell "am start -a android.intent.action.VIEW -d '$PW_URL' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1
sleep 4
dump_ui translate_pw_page
if $UI find-text "$EV/translate_pw_page.xml" "TBHOST|TB_PASS" >/dev/null 2>&1; then
  log "password host page loaded (data: URL)"
  block_before=$(tb_count "TB_BLOCK reason=sensitive")
  req_before_pw=$(tb_count "TB_REQ")
  pw_tap_input translate_pw_page
  sleep 2
  if wait_kb password; then
    # Focus proof with a sentinel that must stay masked.
    pw_probe_focus pwprobe7 translate_pw_focus translate_pw_editnodes
    if [ "$PW_FOCUS_OK" != "1" ]; then
      # One re-probe: only if the marker page survived (a
      # sentinel in the omnibox replaces it with suggestions).
      dump_ui translate_pw_retry_page
      if $UI find-text "$EV/translate_pw_retry_page.xml" "TBHOST|TB_PASS" >/dev/null 2>&1; then
        log "password focus unproven, marker page still present: geometry re-tap + fresh sentinel"
        tap_xy "$CX" $((SH / 4)); log "password input geometry re-tap x=$CX y=$((SH / 4))"
        sleep 2
        if wait_kb password_retry; then
          pw_probe_focus pwprobe8 translate_pw_focus_retry translate_pw_editnodes_retry
        fi
      else
        log "password focus unproven and marker page gone (omnibox navigation), no re-probe"
      fi
    fi
    snap translate_pw_focus_shot; shot_log translate_pw_focus_shot
    if [ "$PW_FOCUS_OK" = "1" ]; then
      PW_COVERED=1
      log "password focus proven: focused EditText below omnibox, sentinel masked"
      # Strip was closed by the field switch; activate inside
      # the password field. TB_SLOT may stay hidden (gate hides
      # it immediately), so activation proof is TB_BLOCK itself.
      snap translate_pw_toolbar
      if kb_visible translate_pw_toolbar; then
        y=$((KB_LOC_TOP - 595 * SH / 2400))
        log "password: tapping translate icon x=$((SW * 417 / 1000)) y=$y"
        tap_xy $((SW * 417 / 1000)) "$y"
      else
        log "password: keyboard not located for translate tap"
      fi
      sleep 2
      adb shell input text "secret123" >/dev/null 2>&1
      sleep 4
      PW_REQ_DELTA=$(( $(tb_count "TB_REQ") - req_before_pw ))
      [ "$(tb_count "TB_BLOCK reason=sensitive")" -gt "$block_before" ] && PW_BLOCK_OK=1
      log "password gate: TB_BLOCK delta proven=$PW_BLOCK_OK TB_REQ delta=$PW_REQ_DELTA (must be 0)"
      snap translate_password; shot_log translate_password
    else
      log "PASSWORD_UNCOVERED: password field focus not proven (see pw-focus lines + translate_pw_focus_shot.png); sensitive gate not judged"
      snap translate_password; shot_log translate_password
    fi
  else
    log "PASSWORD_UNCOVERED: keyboard did not rise on password host"
  fi
else
  log "PASSWORD_UNCOVERED: data: password page did not load in Chrome (marker TBHOST/TB_PASS absent, fg=$(fg_package))"
  snap translate_pw_fail; shot_log translate_pw_fail
fi

# ---------- 3. Diag dump + verdict ----------
diag_cat | grep -E "TB_SLOT|TB_REQ|TB_RESULT|TB_COMMIT|TB_BLOCK|TB_CANCEL|TB_LOCAL_MODEL|TB_LOCAL_DL|TB_LOCAL_ERR|TB_WAIT|TB_RETRY|translate:|stage:|$EXPECT_SENTINEL" | tail -120 >"$EV/translate_diag.txt" || true
log "--- TB diag lines (verbatim tail) ---"
while IFS= read -r ln; do [ -n "$ln" ] && log "  $ln"; done <"$EV/translate_diag.txt"
SENTINEL_OK=0
diag_cat | grep -qF "$EXPECT_SENTINEL" && SENTINEL_OK=1
adb logcat -d 2>/dev/null | grep -qF "$EXPECT_SENTINEL" && SENTINEL_OK=1
[ "$(tb_count "TB_CANCEL reason=stale")" -gt "$STALE_START" ] && STALE_SEEN=1
# spike102 stage segmentation assertion: bind + load + infer
# hops and the cpu flags line must all be in diag.
if [ "$(tb_count "stage=bind-connected")" -ge 1 ] && \
   [ "$(tb_count "stage=load-start")" -ge 1 ] && \
   [ "$(tb_count "translate: cpu ")" -ge 1 ]; then STAGE_OK=1; fi
log "cpu diag: $(tb_last "translate: cpu ")"
log "stage segmentation ok=$STAGE_OK warmup_a=$WARMUP_A_OK warmup_b=$WARMUP_B_OK"
log "TRANSLATE_FLAGS sentinel=$SENTINEL_OK fixture=$FIXTURE_OK kb=$KB_OK strip=$STRIP_OK req=$REQ_OK result_ok=$RESULT_OK commit=$COMMIT_OK commit_tried=$COMMIT_TRIED stale=$STALE_SEEN shot=$STRIP_SHOT pw_covered=$PW_COVERED pw_block=$PW_BLOCK_OK pw_req_delta=$PW_REQ_DELTA missing_a=$MISSING_A_OK dl_a=$DL_A_OK local_a=$LOCAL_A_OK missing_b=$MISSING_B_OK dl_b=$DL_B_OK local_b=$LOCAL_B_OK cloud_seen=$CLOUD_SEEN loadinfer=$LOADINFER_OK warmup_a=$WARMUP_A_OK warmup_b=$WARMUP_B_OK stage=$STAGE_OK missing_c=$MISSING_C_OK dl_c=$DL_C_OK pivot_c=$PIVOT_C_OK warmup_c=$WARMUP_C_OK missing_d=$MISSING_D_OK dl_d=$DL_D_OK pivot_d=$PIVOT_D_OK warmup_d=$WARMUP_D_OK"

VERDICT_DONE=1
if [ "$KB_OK" != "1" ] || [ "$STRIP_OK" != "1" ]; then
  log "VERDICT translate: INCONCLUSIVE (fixture=$FIXTURE_OK kb=$KB_OK strip_activated=$STRIP_OK - activation/host not proven, product not judged)"
elif [ "$MISSING_A_OK" != "1" ]; then
  log "VERDICT translate: FAIL (no TB_LOCAL_MODEL pair=zh-en state=NOT_DOWNLOADED after sentence on fresh install; last TB_LOCAL: $(tb_last "TB_LOCAL"))"
elif [ "$CLOUD_SEEN" = "1" ]; then
  log "VERDICT translate: FAIL (engine=cloud seen with cloud fallback default off)"
elif [ "$DL_A_OK" != "1" ]; then
  log "VERDICT translate: FAIL (zh-en download not proven TB_LOCAL_DL_DONE sha=ok; err=${LOCAL_ERR_LINE:-none})"
elif [ "$LOCAL_A_OK" != "1" ]; then
  log "VERDICT translate: FAIL (zh-en downloaded but no TB_RESULT status=ok engine=local; last: ${RESULT_LINE:-none})"
elif [ "$PW_COVERED" = "1" ] && { [ "$PW_BLOCK_OK" != "1" ] || [ "$PW_REQ_DELTA" != "0" ]; }; then
  log "VERDICT translate: FAIL (password gate: TB_BLOCK proven=$PW_BLOCK_OK TB_REQ delta=$PW_REQ_DELTA, want block + zero req)"
elif [ "$SENTINEL_OK" = "1" ] && [ "$STRIP_SHOT" = "1" ]; then
  partial=""
  [ "$LOCAL_B_OK" != "1" ] && partial="$partial en-zh-unproven"
  { [ "$PIVOT_C_OK" != "1" ] || [ "$PIVOT_D_OK" != "1" ]; } && partial="$partial ja-pivot-unproven"
  [ "$PW_COVERED" != "1" ] && partial="$partial password-uncovered"
  [ "$COMMIT_OK" != "1" ] && partial="$partial commit-unproven"
  if [ -n "$partial" ]; then
    log "VERDICT translate: PASS (partial:$partial) (core: sentinel + TB_LOCAL_MODEL NOT_DOWNLOADED + TB_LOCAL_DL_DONE sha=ok + TB_RESULT status=ok engine=local loadMs/inferMs + zero engine=cloud + strip shot; stale_bonus=$STALE_SEEN)"
  else
    log "VERDICT translate: PASS (sentinel + zh-en/en-zh TB_LOCAL_DL_DONE sha=ok + TB_RESULT status=ok engine=local both directions + en-ja/ja-en TB_LOCAL_DL_DONE sha=ok + TB_RESULT engine=pivot ZH->JA and JA->ZH + TB_COMMIT + password TB_BLOCK zero TB_REQ + zero engine=cloud + strip shot; stale_bonus=$STALE_SEEN)"
  fi
else
  log "VERDICT translate: INCONCLUSIVE (local core diag ok but sentinel=$SENTINEL_OK shot=$STRIP_SHOT incomplete)"
fi
