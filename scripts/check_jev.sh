#!/usr/bin/env bash
# Check: JEV full chain self-test (spike67, user rule 2026-12-16
# "test it yourself before giving it to me").
# Flow: open the test.5202014.xyz JEV chat fixture (preset
# types-mixed spike70: pat/recall/redpacket/voice/sticker/
# quote + text question last) in Chrome, focus the
# fixture input so the Lingxi keyboard rises, tap the toolbar AI
# icon (5th of 6 equal-width icons, x=750 per-mille, bar y=65
# per-mille, measured run #8 / spike51-63), approve the system
# screen-capture consent dialog if it appears, then poll logcat
# for the flow terminal line.
# PASS criterion (product): "stage: terminal ... draft-done
# total=N" with N>=1, i.e. candidates reached the panel, plus
# vision:/draft: provider lines in diag/logcat. draft-empty,
# fail terminals and deadline terminals are FAIL with the typed
# reason copied verbatim (network/balance/key/timeout) - never
# judged PASS. Navigation/geometry misses are INCONCLUSIVE.
# Screenshots: jev_fixture.png (chat + keyboard), jev_panel.png
# (terminal panel), jev_diag_*.png (diag pinned section).
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK jev (spike67 JEV full-chain self-test) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.148 (20270237)}"
EXPECT_SENTINEL="logging enabled version=$EXPECT_VERSION"
log "expected sentinel: $EXPECT_SENTINEL"

VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT jev: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
CX=$((SW / 2))
log "screen ${SW}x${SH}"
# Run #71: reset_ime_process ran AFTER the keyboard was verified
# up (jev_kbprobe_2 pos=down); force-stop dropped the IME window
# and nothing re-focused the fixture input, so every pre-AI probe
# read blue_n=0, the AI icon was never tapped and the poll burned
# 315s. Reset BEFORE the fixture/input focus instead (same order
# as handwriting_start), so the input tap starts a fresh service.
reset_ime_process jev_start
FIXTURE_URL="https://test.5202014.xyz/fixture/jev-chat/view#preset=types-mixed"

jev_logcat() {
  adb logcat -d 2>/dev/null | grep -E "\[JevPlugin\]|vision: provider=|draft: provider=|judge: outcome=|types: |dossier: |vision upload: |vision shards:|vision completeness:|model call route=vision" | tail -300
}

# ---------- 1. Open fixture in Chrome ----------
# Run #48: fixture never loaded (Chrome new-tab page in
# jev_fixture_loaded.png), yet the script still tapped the AI
# icon and polled 180s for a terminal that could not come.
# Two bench-side causes to defend: the URL fragment
# (#preset=types-mixed) is a comment start for the device
# shell when adb joins its arguments, so the URL must reach
# `am` single-quoted; and a VIEW intent into an already-open
# Chrome can land on the new-tab page, so launch is retried
# and the fixture marker is verified before anything else
# runs. No marker = fast INCONCLUSIVE with the visible texts
# and address-bar content logged, never a blind 180s poll.
FIXTURE_OK=0
for launch in 1 2 3; do
  case $launch in
    1) adb shell "am start -a android.intent.action.VIEW -d '$FIXTURE_URL' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1 ;;
    2) adb shell monkey -p com.android.chrome -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
       sleep 3
       adb shell "am start -a android.intent.action.VIEW -d '$FIXTURE_URL' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1 ;;
    3) adb shell "am start -a android.intent.action.VIEW -d '$FIXTURE_URL'" >/dev/null 2>&1 ;;
  esac
  log "jev fixture launch attempt $launch (url=$FIXTURE_URL)"
  for i in $(seq 1 8); do
    sleep 2
    dump_ui "jev_fixture_try${launch}_$i"
    if anr_present "$EV/jev_fixture_try${launch}_$i.xml"; then
      log "LAUNCHER_ANR (jev fixture launch $launch pass $i)"
      save_anr_evidence "$EV/jev_fixture_try${launch}_$i.xml" "jev_fixture_try${launch}_$i"
      clear_anr "$EV/jev_fixture_try${launch}_$i.xml" "jev_fixture_try${launch}_$i" || true
      continue
    fi
    for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
      if find_tap "$EV/jev_fixture_try${launch}_$i.xml" "$t"; then
        log "jev fixture launch $launch pass $i: chrome FRE tapped '$t'"; sleep 2; break
      fi
    done
    if $UI find-text "$EV/jev_fixture_try${launch}_$i.xml" "明天记得带票|阿哲|恭喜发财" >/dev/null 2>&1; then
      FIXTURE_OK=1; log "jev fixture chat marker seen (launch $launch pass $i)"; break
    fi
  done
  [ "$FIXTURE_OK" = "1" ] && break
  dump_ui "jev_fixture_fail$launch"
  log "jev fixture marker NOT seen after launch $launch (fg=$(fg_package)); visible texts:"
  $UI all-text "$EV/jev_fixture_fail$launch.xml" 2>/dev/null | head -20 | \
    while IFS= read -r ln; do log "jev fixture-fail text: $ln"; done
  log "jev fixture-fail address bar: [$($UI text-by-rid "$EV/jev_fixture_fail$launch.xml" "url_bar" 2>/dev/null | tr -d '\r')]"
done
log "FIXTURE_OK=$FIXTURE_OK foreground=$(fg_package)"
snap jev_fixture_loaded
if [ "$FIXTURE_OK" != "1" ]; then
  log "JEV_FIXTURE_NOT_LOADED fast-fail: skipping input focus, AI tap and terminal poll (run #48 blind-poll lesson)"
fi

# ---------- 2. Focus fixture input, keyboard rises ----------
# The fixture input bar sits at the bottom; tap its centre-left.
# Web input node may appear in the dump as EditText; geometry
# fallback: x=42% y=SH-70px area above the nav bar. Frame
# height alone does not prove the keyboard rose (dumpsys
# retains the hidden frame, run #48 visual), so the blue
# return key is probed too (run #48 glide_english blue=0.750
# in screen x850..990 y875..940 per-mille; no-keyboard pages
# read <=0.234).
jev_kb_visible() { # $1 = shot basename already snapped
  # Run #60: frame+image dual evidence (lib kb_locate_shot),
  # same rule as visual. Bottom bands missed the fixture
  # keyboard (blue=0.000) and KB_OK=0 blocked the AI tap while
  # a leftover capture died unapproved.
  # Run #81: image evidence alone verified Gboard as Lingxi
  # (its enter/theme keys are blue too). Identity first:
  # default + bound IME must be Lingxi, else this is NOT our
  # keyboard however blue it looks.
  if ! assert_default_ime "jev_kb:$1"; then
    log "jev kb identity FAIL ($1): keyboard on screen is not verified Lingxi - not counting as KB_OK"
    JEV_KB_POS=none; return 1
  fi
  kb_locate_shot "$1" "$SH" && JEV_KB_POS="$KB_POS" || { JEV_KB_POS=none; return 1; }
}
jev_kb_stable() { # $1 = label; same pos twice, 2s apart, fg Chrome
  local pos1
  [ "$(fg_package)" = "com.android.chrome" ] || { log "jev kb stable ($1): fg=$(fg_package) not Chrome"; return 1; }
  snap "jev_kbstable_$1"
  jev_kb_visible "jev_kbstable_$1" || return 1
  pos1="$JEV_KB_POS"
  sleep 2
  snap "jev_kbstable_$1"
  # Run #62: 126px two-state oscillation (pos up<->down) is
  # normal; tap_toolbar_pm handles it by same-state recurrence
  # + post-tap verification. Gate only needs keyboard visible
  # twice with fg Chrome, any pos.
  if jev_kb_visible "jev_kbstable_$1" && [ "$(fg_package)" = "com.android.chrome" ]; then
    log "jev keyboard stable-enough ($1, pos ${pos1}->${JEV_KB_POS}, fg=Chrome; two-state handled in tap_toolbar_pm run62)"
    return 0
  fi
  log "jev keyboard NOT stable ($1, pos ${pos1}->${JEV_KB_POS}, fg=$(fg_package))"
  return 1
}
# Tap the fixture input row to (re)raise the keyboard. Only call
# when the keyboard is proven DOWN (kb locate pos=none): with the
# keyboard up the same geometry lands on the bottom key row.
jev_refocus_input() { # $1 = label
  [ "$(fg_package)" = "com.android.chrome" ] || { log "jev refocus ($1): fg=$(fg_package) not Chrome - tap SKIPPED"; return 1; }
  dump_ui "jev_input_$1"
  # run46: Chrome translate bar covers fixture input; dismiss its X
  if $UI find-text "$EV/jev_input_$1.xml" "Chinese \(Simplified\)" >/dev/null 2>&1; then
    log "jev dismissing Chrome translate bar ($1)"
    tap_xy $((SW * 93 / 100)) $((SH - 133)); sleep 2
    dump_ui "jev_input_$1"
  fi
  XY=$($UI find-text "$EV/jev_input_$1.xml" "发送" 2>/dev/null || true)
  if is_xy "$XY"; then
    read -r SX SY <<<"$XY"
    tap_xy $((SW * 42 / 100)) "$SY"
    log "jev input tap at $((SW * 42 / 100)),$SY (send-button row, $1)"
  else
    tap_xy $((SW * 42 / 100)) $((SH - 140))
    log "jev input tap geometry fallback ($1)"
  fi
  sleep 3
}
KB_OK=0
if [ "$FIXTURE_OK" = "1" ]; then
  # Run #81: up to 5 rounds - a foreign IME (Gboard) bound to
  # the fixture field needs default re-assert (inside
  # jev_kb_visible) PLUS a refocus tap to rebind the client
  # before Lingxi can rise; 3 rounds could expire mid-recovery.
  for i in 1 2 3 4 5; do
    snap "jev_kbprobe_$i"
    if jev_kb_visible "jev_kbprobe_$i"; then KB_OK=1; log "jev keyboard verified visible (try $i)"; break; fi
    jev_refocus_input "try$i"
  done
  if [ "$KB_OK" != "1" ]; then
    snap jev_kbprobe_final
    if jev_kb_visible jev_kbprobe_final; then KB_OK=1; log "jev keyboard verified visible (after retries)"; fi
  fi
fi
# (reset_ime_process moved to check start, run #71 - see above;
# resetting here would kill the just-raised keyboard.)
consent_pregrant jev_before_ai
log "KB_OK=$KB_OK"
sleep 2
snap jev_fixture

# ---------- 3. Tap toolbar AI icon, poll terminal ----------
TERMINAL=""
CONSENT_TAPPED=0
if [ "$KB_OK" = "1" ] && [ "$FIXTURE_OK" = "1" ]; then
  FR="$(ime_frame_now)"
  # Run #52: bottom-anchored toolbar point; live-frame per-mille
  # (1048 tall) put AI_Y in the candidate strip.
  log "jev AI toolbar tap (measured toolbar-y, live frame [$FR])"
  # Run #56: single measured y=1373 tapped while the plate sat
  # lower, landed on the fixture page, blur hid the keyboard and
  # no stage ever fired. tap_toolbar_pm now double-measures and
  # skips blind taps; retry the whole tap up to 3x, with a
  # pre/+1s/+3s diag shot sequence on the first landed tap.
  # spike140 run59: visual segment JEV panel left a stale terminal
  # in logcat; only a NEW terminal counts. Run #88: baseline was
  # taken AFTER the tap loop, but try1 had already triggered the
  # full chain (misjudged TOOLBAR_TAP_NO_TRANSITION, tries 2-3
  # deferred), so baseline=1 already included this run's terminal
  # and the poll waited 315s for a count that could never rise.
  # Take baseline BEFORE the first AI tap; also remember the last
  # terminal line itself so a new terminal is recognised even if
  # the tail-window count does not rise (stale line scrolled out).
  TERM_BASE=$(jev_logcat | grep -cE "stage: terminal .* (draft-done|draft-empty|fail)" || true)
  TERM_BASE_LINE=$(jev_logcat | grep -E "stage: terminal .* (draft-done|draft-empty|fail)" | tail -1)
  log "jev terminal baseline=$TERM_BASE (pre-AI-tap, run88)"
  _ai_tapped=0
  for _ai_try in 1 2 3; do
    # Run #88 fallback: an earlier try may already have triggered
    # the chain despite a no-transition verdict. If a NEW terminal
    # line is already present, do not tap again - go straight to
    # the poll, which backfills TERMINAL from it.
    _term_last=$(jev_logcat | grep -E "stage: terminal .* (draft-done|draft-empty|fail)" | tail -1)
    if [ -n "$_term_last" ] && [ "$_term_last" != "$TERM_BASE_LINE" ]; then
      log "jev new terminal already present before try $_ai_try (earlier tap triggered chain, run88): $_term_last"
      _ai_tapped=1
      break
    fi
    # Refresh this try's baseline right before its tap, but only
    # downward: a count that rose since the pre-tap baseline may
    # be this run's own terminal and must never be absorbed into
    # the baseline (run88); a falling count is the tail window
    # sliding past a stale line.
    _term_now=$(jev_logcat | grep -cE "stage: terminal .* (draft-done|draft-empty|fail)" || true)
    if [ "$_term_now" -lt "$TERM_BASE" ]; then
      TERM_BASE="$_term_now"
      log "jev terminal baseline refreshed down to $TERM_BASE before try $_ai_try"
    fi
    log "DIAG_SEQ jev pre-tap try $_ai_try fg=$(fg_package) frame=[$(ime_frame_now)]"
    # Run #57: tap only on a position-stable keyboard; the
    # double-double toolbar measure in lib.sh is the second gate.
    if ! jev_kb_stable "pre_ai_try$_ai_try"; then
      log "jev AI tap deferred try $_ai_try (keyboard not position-stable) - settling"
      # Run #71 belt-and-braces: keyboard proven down (pos=none)
      # before any AI tap = re-focus the fixture input to raise
      # it again instead of deferring into a dead poll.
      if [ "${JEV_KB_POS:-none}" = "none" ]; then
        log "jev keyboard down before AI tap (try $_ai_try) - refocusing fixture input"
        jev_refocus_input "pre_ai_try$_ai_try"
      fi
      sleep 3
      continue
    fi
    if tap_toolbar_pm "$SW" "$SH" 750 "jev AI toolbar icon try$_ai_try" jev_toolbar_probe; then
      _ai_tapped=1
      sleep 1; snap jev_diag_ai_1s
      log "DIAG_SEQ jev +1s fg=$(fg_package) frame=[$(ime_frame_now)] shot=jev_diag_ai_1s.png"
      sleep 2; snap jev_diag_ai_3s
      log "DIAG_SEQ jev +3s fg=$(fg_package) frame=[$(ime_frame_now)] shot=jev_diag_ai_3s.png"
      adb logcat -d 2>/dev/null | grep -iE "onWindowShown|onWindowHidden|onStartInput|onFinishInput" | tail -5 | \
        while IFS= read -r ln; do log "DIAG_SEQ logcat: $ln"; done
      break
    fi
    log "jev AI tap skipped try $_ai_try (toolbar unstable) - settling"
    sleep 3
  done
  log "jev AI tapped=$_ai_tapped"
  WAIT_S=0
  for i in $(seq 1 72); do
    # Run #81: AI tap landed in Gboard (fg latin, Theme page)
    # and the poll burned the full 315s. A foreign IME in the
    # foreground after the tap can never produce a terminal:
    # abort fast as bench INCONCLUSIVE instead.
    if [ "$(fg_package)" = "com.google.android.inputmethod.latin" ]; then
      log "jev ABORT poll: fg=Gboard (latin) at ${WAIT_S}s - AI tap hit a foreign IME (run81 shape), no terminal can come"
      break
    fi
    # Run #60: capture dies ~12s unapproved; 5s polls with
    # 3-attempt dumps missed the consent window. Poll 2s with
    # 1-attempt dumps for the first 30s, then 5s.
    if [ "$WAIT_S" -lt 30 ]; then sleep 2; WAIT_S=$((WAIT_S + 2)); else sleep 5; WAIT_S=$((WAIT_S + 5)); fi
    # System screen-capture consent dialog (first capture only)
    DUMP_ATTEMPTS=1 dump_ui "jev_wait$i"
    # Run55: Process-system ANR + IME picker sat over the fixture;
    # consent-geometry tap fired blind into it. ANR first: Wait
    # once per poll, never Close system, no geometry tap under ANR.
    if anr_present "$EV/jev_wait$i.xml"; then
      log "jev ANR present at ${WAIT_S}s - tapping Wait, skipping consent geometry"
      find_tap "$EV/jev_wait$i.xml" "^Wait$" || true
      sleep 3
    elif $UI find-text "$EV/jev_wait$i.xml" "Choose input method" >/dev/null 2>&1; then
      log "jev IME picker present at ${WAIT_S}s - back to dismiss, no blind tap"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
    # Run #52: dump_ui fails (UI not idle) while the consent dialog
    # is up over Chrome+IME, find_tap saw an empty dump, consent was
    # never approved and capture died "permission not granted" in
    # 7.8s. Fall back to the measured Start-now geometry (x790
    # y665 per-mille of screen, run50/52 dialog) when the dump is
    # empty or carries the dialog title without a tappable button.
    elif find_tap "$EV/jev_wait$i.xml" "^(Start now|立即开始|开始)$"; then
      CONSENT_TAPPED=$((CONSENT_TAPPED + 1))
      log "jev consent dialog approved (Start now) at ${WAIT_S}s"
      sleep 2
    elif $UI find-text "$EV/jev_wait$i.xml" "Start recording or casting" >/dev/null 2>&1; then
      snap "jev_consent_probe$i"
      _cw=$(python3 "$ROOT/scripts/pngprobe.py" "$EV/jev_consent_probe$i.png" \
        $((SW * 100 / 1000)) $((SH * 340 / 1000)) \
        $((SW * 900 / 1000)) $((SH * 700 / 1000)) 2>/dev/null)
      _cwhite=$(printf '%s' "$_cw" | sed -n 's/.*white=\([0-9.]*\).*/\1/p')
      log "jev consent geometry check $i: dump_empty=$([ -s "$EV/jev_wait$i.xml" ] && echo 0 || echo 1) dialog-band ${_cw:-<failed>}"
      if [ -n "$_cwhite" ] && awk -v w="$_cwhite" 'BEGIN{exit !(w>=0.55)}'; then
        tap_xy $((SW * 790 / 1000)) $((SH * 665 / 1000))
        CONSENT_TAPPED=$((CONSENT_TAPPED + 1))
        log "jev consent dialog approved (geometry Start now) at ${WAIT_S}s"
        sleep 2
      fi
    fi
    # Run #57: no stage/consent after the tap = tap eaten by
    # oscillation (keyboard candidate state, frame gone). Retry
    # at 20s and 45s, but only on a re-proven stable keyboard;
    # never tap through a panel/consent (logcat stage or a
    # consent tap above already proves the flow started).
    if { [ "$WAIT_S" = "20" ] || [ "$WAIT_S" = "44" ]; } && [ "$CONSENT_TAPPED" = "0" ]; then
      jev_logcat >"$EV/jev_poll_pre_retry.txt"
      if ! grep -qE "stage:|vision: provider=" "$EV/jev_poll_pre_retry.txt"; then
        log "jev AI retry at ${WAIT_S}s: no stage/consent yet - re-proving stable keyboard before retap"
        if jev_kb_stable "ai_retry_${WAIT_S}s"; then
          tap_toolbar_pm "$SW" "$SH" 750 "jev AI toolbar retry (no stage/consent after ${WAIT_S}s)" jev_toolbar_probe
          sleep 2
        elif [ "${JEV_KB_POS:-none}" = "none" ]; then
          # Keyboard down and no stage yet (run #71 shape):
          # re-raise it via the fixture input, re-prove, retap.
          log "jev AI retry at ${WAIT_S}s: keyboard down - refocusing fixture input before retap"
          jev_refocus_input "ai_retry_${WAIT_S}s"
          if jev_kb_stable "ai_retry_${WAIT_S}s_refocus"; then
            tap_toolbar_pm "$SW" "$SH" 750 "jev AI toolbar retry after refocus (no stage/consent after ${WAIT_S}s)" jev_toolbar_probe
            sleep 2
          else
            log "jev AI retry at ${WAIT_S}s SKIPPED after refocus: keyboard still not stable (fg=$(fg_package)) - no blind tap"
          fi
        else
          log "jev AI retry at ${WAIT_S}s SKIPPED: keyboard not stable (fg=$(fg_package)) - no blind tap"
        fi
      fi
    fi
    jev_logcat >"$EV/jev_poll.txt"
    LAST=$(grep -E "stage:|vision: provider=|draft: provider=" "$EV/jev_poll.txt" | tail -1)
    log "jev poll $i (${WAIT_S}s) last: ${LAST:-<none yet>}"
    TERM_NOW=$(grep -cE "stage: terminal .* (draft-done|draft-empty|fail)" "$EV/jev_poll.txt" || true)
    TERM_LAST=$(grep -E "stage: terminal .* (draft-done|draft-empty|fail)" "$EV/jev_poll.txt" | tail -1)
    # Backfill (run88): accept an already-present NEW terminal
    # (line differs from the pre-tap baseline line) even when the
    # count has only reached, not exceeded, the baseline - never
    # idle-poll past a terminal that is already on record. An
    # unchanged stale line (spike140) still does not count.
    if [ "$TERM_NOW" -gt "$TERM_BASE" ] || { [ -n "$TERM_LAST" ] && [ "$TERM_LAST" != "$TERM_BASE_LINE" ]; }; then
      TERMINAL="$TERM_LAST"
      log "jev terminal after ${WAIT_S}s: $TERMINAL"
      break
    fi
  done
  log "jev wait total ${WAIT_S}s consent_tapped=$CONSENT_TAPPED"
fi
sleep 2
snap jev_panel
jev_logcat >"$EV/logcat_jev.txt" || true
log "--- jev lines (verbatim) ---"
grep -E "stage:|vision: provider=|draft: provider=|judge: outcome=|ocr summary|ocr\(ppocr\)|ocr timing: path=ppocr|ppocr warmup|attribution:|types: |dossier: |vision upload: |vision shards:|vision completeness:|model call route=vision" \
  "$EV/logcat_jev.txt" 2>/dev/null | tail -60 | tee -a "$EV/results.txt" || true
log "--- end jev lines ---"

# ---------- 4. Diagnostics page (sentinel + pinned lines) ----------
adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
sleep 3
DIAG_OPEN=0
for i in $(seq 1 20); do
  dump_ui "jev_diag_try$i"
  if anr_present "$EV/jev_diag_try$i.xml"; then
    clear_anr "$EV/jev_diag_try$i.xml" "jev_diag_try$i" || true
    continue
  fi
  if $UI find-text "$EV/jev_diag_try$i.xml" "Glide typing|Horizontal candidate style" >/dev/null 2>&1; then
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2; continue
  fi
  if find_tap "$EV/jev_diag_try$i.xml" "View JevLog \(diagnostics\)" || \
     find_tap "$EV/jev_diag_try$i.xml" "JevLog"; then
    DIAG_OPEN=1; log "jev diagnostics row tapped on pass $i"; break
  fi
  adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
  sleep 1
done
log "DIAG_OPEN=$DIAG_OPEN"
: >"$EV/jev_diag_text.txt"
if [ "$DIAG_OPEN" = "1" ]; then
  for i in 1 2 3 4; do
    sleep 1
    dump_ui "jev_diag_$i"; snap "jev_diag_$i"
    $UI all-text "$EV/jev_diag_$i.xml" 2>/dev/null >>"$EV/jev_diag_text.txt"
    adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH / 3)) 300 >/dev/null 2>&1
  done
  log "--- diag pinned lines (verbatim) ---"
  grep -hE "logging enabled|vision:|vision shards:|vision completeness:|shards:|completeness:|draft:|judge:|terminal:|types:|dossier:|vision upload:|ocr summary|ocr\(ppocr\)|ppocr warmup" "$EV/jev_diag_text.txt" 2>/dev/null \
    | sort -u | tee -a "$EV/results.txt" || true
  log "--- end diag pinned lines ---"
fi

# ---------- 5. Verdict ----------
SENTINEL_OK=0
grep -hqF "$EXPECT_SENTINEL" "$EV/jev_diag_text.txt" 2>/dev/null && SENTINEL_OK=1
TOTAL=$(printf '%s' "$TERMINAL" | sed -n 's/.*draft-done total=\([0-9]*\).*/\1/p')
VISION_LINE=$(grep -h "vision: provider=" "$EV/logcat_jev.txt" "$EV/jev_diag_text.txt" 2>/dev/null | tail -1)
DRAFT_LINE=$(grep -h "draft: provider=" "$EV/logcat_jev.txt" "$EV/jev_diag_text.txt" 2>/dev/null | tail -1)
log "JEV_FLAGS sentinel=$SENTINEL_OK fixture=$FIXTURE_OK kb=$KB_OK consent=$CONSENT_TAPPED total=${TOTAL:-none}"
log "vision line: ${VISION_LINE:-<none>}"
log "draft line: ${DRAFT_LINE:-<none>}"
# spike70 product criteria: typed counts must show the redpacket
# (local-OCR subset) and the dossier must have keyed on the title.
# Run #88: plain grep "types: " tail-1 across logcat+diag picked
# the vision shards slots line (pat/redpacket/text subset, its
# "types:" follows "other") instead of the final types line, so
# types_full read 0 on a full set. Anchor on the final line
# shape "] types: pat=" (shards lines never match), logcat last
# line first, diag only if logcat has none; last-resort fallback
# keeps the old scan minus shards lines.
TYPES_LINE=$(grep -h "] types: pat=" "$EV/logcat_jev.txt" 2>/dev/null | tail -1)
[ -z "$TYPES_LINE" ] && TYPES_LINE=$(grep -h "] types: pat=" "$EV/jev_diag_text.txt" 2>/dev/null | tail -1)
[ -z "$TYPES_LINE" ] && TYPES_LINE=$(grep -h "types: " "$EV/logcat_jev.txt" "$EV/jev_diag_text.txt" 2>/dev/null | grep -v "vision shards:" | tail -1)
DOSSIER_LINE=$(grep -h "dossier: state=" "$EV/logcat_jev.txt" "$EV/jev_diag_text.txt" 2>/dev/null | tail -1)
TYPES_OK=0; printf '%s' "$TYPES_LINE" | grep -q "redpacket=" && TYPES_OK=1
# spike136: local-blind fallback must restore the full type set;
# quote/sticker/voice are invisible to PP-OCR (run49 subset).
TYPES_FULL=0
if printf '%s' "$TYPES_LINE" | grep -q "quote=" && printf '%s' "$TYPES_LINE" | grep -q "sticker=" && printf '%s' "$TYPES_LINE" | grep -q "voice="; then TYPES_FULL=1; fi
DOSSIER_OK=0; printf '%s' "$DOSSIER_LINE" | grep -qE "state=(new|hit)" && DOSSIER_OK=1
log "types line: ${TYPES_LINE:-<none>}"
log "dossier line: ${DOSSIER_LINE:-<none>}"
log "JEV_TYPES_FLAGS types_ok=$TYPES_OK types_full=$TYPES_FULL dossier_ok=$DOSSIER_OK"
# spike104: judge must answer (primary ok or fallback-judge ok,
# never silent degraded) and the whole flow stays in budget
# (device target <=20s; bench budget 30s for emulator/network).
JUDGE_LINE=$(grep -h "judge: outcome=" "$EV/logcat_jev.txt" "$EV/jev_diag_text.txt" 2>/dev/null | tail -1)
JUDGE_OK=0; printf '%s' "$JUDGE_LINE" | grep -qE "outcome=(ok|ok-fallback)" && JUDGE_OK=1
FLOW_MS=$(printf '%s' "$TERMINAL" | sed -n 's/.*t=\([0-9]*\)ms.*/\1/p')
FLOW_OK=1
if [ -n "$FLOW_MS" ] && [ "$FLOW_MS" -gt 30000 ]; then FLOW_OK=0; fi
log "judge line: ${JUDGE_LINE:-<none>}"
log "JEV_BUDGET_FLAGS judge_ok=$JUDGE_OK flow_ms=${FLOW_MS:-none} flow_ok=$FLOW_OK"
# spike133: local OCR must be the PP-OCR bridge path (run check_ocr
# first so the model is READY; unavailable->vision is the degraded
# segment and does NOT satisfy path_ppocr). No legacy path strings.
OCR_PPOCR_LINE=$(grep -hE "ocr\(ppocr\): lines=" "$EV/logcat_jev.txt" "$EV/jev_diag_text.txt" 2>/dev/null | tail -1)
[ -z "$OCR_PPOCR_LINE" ] && OCR_PPOCR_LINE=$(grep -h "ocr summary: path=ppocr" "$EV/logcat_jev.txt" "$EV/jev_diag_text.txt" 2>/dev/null | tail -1)
PATH_PPOCR_OK=0; [ -n "$OCR_PPOCR_LINE" ] && PATH_PPOCR_OK=1
NO_LEGACY_OK=1
grep -hqE "path=mlkit|ocr\(mlkit\)|mlkit warmup" "$EV/logcat_jev.txt" "$EV/jev_diag_text.txt" 2>/dev/null && NO_LEGACY_OK=0
OCR_LINES=$(printf '%s' "$OCR_PPOCR_LINE" | sed -n 's/.*lines=\([0-9]*\).*/\1/p')
LINES_OK=0; [ -n "$OCR_LINES" ] && [ "$OCR_LINES" -ge 1 ] && LINES_OK=1
UNAVAILABLE_SEEN=0
grep -hq "ocr(ppocr): unavailable" "$EV/logcat_jev.txt" "$EV/jev_diag_text.txt" 2>/dev/null && UNAVAILABLE_SEEN=1
log "ocr ppocr line: ${OCR_PPOCR_LINE:-<none>}"
FALLBACK_SEEN=0
grep -hq "ocr(ppocr): insufficient" "$EV/logcat_jev.txt" "$EV/jev_diag_text.txt" 2>/dev/null && FALLBACK_SEEN=1
# spike135: PP-OCR conf must propagate (geometry confAvg permille
# >=550; the double-softmax bug pinned it at 0).
GEO_LINE=$(grep -h "ocr(ppocr) geometry:" "$EV/logcat_jev.txt" "$EV/jev_diag_text.txt" 2>/dev/null | tail -1)
CONF_AVG=$(printf '%s' "$GEO_LINE" | sed -n 's/.*confAvg=\(-\{0,1\}[0-9]*\).*/\1/p')
CONF_OK=0; [ -n "$CONF_AVG" ] && [ "$CONF_AVG" -ge 550 ] && CONF_OK=1
log "ocr geometry line: ${GEO_LINE:-<none>}"
log "JEV_OCR_FLAGS path_ppocr=$PATH_PPOCR_OK no_legacy=$NO_LEGACY_OK lines_ok=$LINES_OK unavailable_seen=$UNAVAILABLE_SEEN fallback_seen=$FALLBACK_SEEN conf_ok=$CONF_OK"

VERDICT_DONE=1
if [ -n "$TOTAL" ] && [ "$TOTAL" -ge 1 ] && [ "$TYPES_OK" = "1" ] && [ "$DOSSIER_OK" = "1" ] && [ "$JUDGE_OK" = "1" ] && [ "$FLOW_OK" = "1" ] && [ "$PATH_PPOCR_OK" = "1" ] && [ "$NO_LEGACY_OK" = "1" ] && [ "$LINES_OK" = "1" ] && [ "$CONF_OK" = "1" ] && [ "$FALLBACK_SEEN" = "1" ] && [ "$TYPES_FULL" = "1" ]; then
  log "VERDICT jev: PASS (candidates total=$TOTAL types+dossier+judge+ppocr ok flow_ms=${FLOW_MS:-none}; terminal: $TERMINAL)"
elif [ -n "$TOTAL" ] && [ "$TOTAL" -ge 1 ]; then
  log "VERDICT jev: FAIL (candidates total=$TOTAL but types_ok=$TYPES_OK dossier_ok=$DOSSIER_OK judge_ok=$JUDGE_OK flow_ok=$FLOW_OK path_ppocr=$PATH_PPOCR_OK no_legacy=$NO_LEGACY_OK lines_ok=$LINES_OK conf_ok=$CONF_OK fallback_seen=$FALLBACK_SEEN types_full=$TYPES_FULL flow_ms=${FLOW_MS:-none}; types: ${TYPES_LINE:-none}; dossier: ${DOSSIER_LINE:-none}; judge: ${JUDGE_LINE:-none})"
elif printf '%s' "$TERMINAL" | grep -qE "draft-empty|fail"; then
  log "VERDICT jev: FAIL (terminal without candidates: $TERMINAL; vision: ${VISION_LINE:-none}; draft: ${DRAFT_LINE:-none})"
elif [ "$FIXTURE_OK" != "1" ]; then
  log "VERDICT jev: INCONCLUSIVE (fixture-not-loaded after 3 launches, marker missing; visible texts/address bar logged above; see jev_fixture_loaded.png)"
elif [ "$KB_OK" != "1" ]; then
  log "VERDICT jev: INCONCLUSIVE (fixture=1 kb=$KB_OK keyboard-not-verified; see jev_fixture.png)"
else
  log "VERDICT jev: INCONCLUSIVE (no terminal line within wait budget; see jev_panel.png)"
fi
