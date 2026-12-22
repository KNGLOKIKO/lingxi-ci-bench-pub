#!/usr/bin/env bash
# Check: spike62 OCR image-to-text v1 (PP-OCRv5 mobile, :ocr process).
# DRAFT prepared in the spike62 build round; pushed in the next push
# round (split-round rule), dispatched in the verification round.
#
# Evidence is the JevLog ocr: lines (diag mirror pinned section):
#   ocr: selftest start state=...
#   ocr: model state -> DOWNLOADING id=ppocrv5-mobile-ocr-v1 ...
#   ocr: download ok size=19651834 sha256 verified extracted; model state -> READY
#   ocr: det done ms=.. boxes=.. img=..
#   ocr: rec done ms=.. blocks=.. chars=.. lowconf=.. cls=off
#   ocr: selftest PASS blocks=.. chars=.. detMs=.. recMs=.. totalMs=..
# The self-test runs the bundled sample image (expected 2 lines:
# Chinese/English mix) through the full :ocr pipeline; PASS needs
# blocks>=1 and chars>0. Photo Picker flow is screenshot-only smoke
# (picker UI is not scriptable reliably); real-device Vivo check
# covers picking, panel commit and clipboard fallback.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK ocr (spike62 OCR selftest) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.133 (20270222)}"
EXPECT_SENTINEL="logging enabled version=$EXPECT_VERSION"
log "expected sentinel: $EXPECT_SENTINEL"

VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT ocr: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
CX=$((SW / 2))
log "screen ${SW}x${SH}"

ocr_logcat() {
  adb logcat -d 2>/dev/null | grep -E "ocr: " | tail -200
}

# ---------- 1. Settings home -> tap OCR selftest row ----------
settings_to_root() {
  adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  local i
  for i in 1 2 3 4 5 6; do
    dump_ui "ocr_root$i"
    if $UI find-text "$EV/ocr_root$i.xml" "Glide typing|Horizontal candidate style" >/dev/null 2>&1; then
      log "settings nav pass $i: Virtual keyboard subpage marker - Back to root"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
      sleep 2
      continue
    fi
    if $UI find-text "$EV/ocr_root$i.xml" "Appearance|Keyboard style|View JevLog|JevLog" >/dev/null 2>&1; then
      log "settings nav pass $i: settings root marker seen"
      return 0
    fi
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    sleep 2
  done
  log "settings nav: root not confirmed - continuing search anyway"
  return 1
}
settings_to_root || true
# run46: test-input keyboard covered lower settings rows; hide+reopen
_fr=$(ime_frame_now); _h=$(frame_height "$_fr")
if [ "${_h:-0}" -ge 600 ] 2>/dev/null; then
  log "ocr hiding keyboard before row search frame=[$_fr] h=$_h"
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
  adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1; sleep 3
  settings_to_root || true
fi
snap ocr_settings_0
ROW_TAPPED=0
# Order independence (run #37): an earlier check may leave the
# settings list at the bottom. Search toward the top first (row
# checked every pass), switch downward once the dump stops
# changing (top reached) or after 12 toward-top passes.
OCR_DIR=up
OCR_TOP_PASSES=0
OCR_PREV_HASH=""
for i in $(seq 1 40); do
  dump_ui "ocr_settings_try$i"
  if anr_present "$EV/ocr_settings_try$i.xml"; then
    log "LAUNCHER_ANR (ocr row pass $i)"
    save_anr_evidence "$EV/ocr_settings_try$i.xml" "ocr_settings_try$i"
    clear_anr "$EV/ocr_settings_try$i.xml" "ocr_settings_try$i" || true
    sleep 1
    continue
  fi
  if $UI find-text "$EV/ocr_settings_try$i.xml" "Glide typing|Horizontal candidate style" >/dev/null 2>&1; then
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    sleep 2
    continue
  fi
  if find_tap "$EV/ocr_settings_try$i.xml" "OCR connectivity test" || \
     find_tap "$EV/ocr_settings_try$i.xml" "OCR 连通测试" || \
     find_tap "$EV/ocr_settings_try$i.xml" "OCR 連通測試"; then
    ROW_TAPPED=1; log "ocr selftest row tapped on pass $i"; break
  fi
  OCR_HASH="$(sha256sum "$EV/ocr_settings_try$i.xml" 2>/dev/null | cut -d' ' -f1)"
  if [ "$OCR_DIR" = "up" ] && { [ "$OCR_TOP_PASSES" -ge 12 ] || { [ "$OCR_TOP_PASSES" -ge 1 ] && [ -n "$OCR_HASH" ] && [ "$OCR_HASH" = "$OCR_PREV_HASH" ]; }; }; then
    OCR_DIR=down
    log "ocr row pass $i: settings top reached after $OCR_TOP_PASSES toward-top pass(es) - searching downward"
  fi
  OCR_PREV_HASH="$OCR_HASH"
  if [ "$OCR_DIR" = "up" ]; then
    OCR_TOP_PASSES=$((OCR_TOP_PASSES + 1))
    scroll_settings_toward_top "$CX" "$SH"
  else
    scroll_settings_toward_bottom "$CX" "$SH"
  fi
done
log "ROW_TAPPED: $ROW_TAPPED top_passes=$OCR_TOP_PASSES"
snap ocr_after_tap

# ---------- 2. Poll for selftest terminal line ----------
# First run downloads the ~19 MB model, then det+rec on the sample.
TERMINAL=""
WAIT_S=0
if [ "$ROW_TAPPED" = "1" ]; then
  for i in $(seq 1 40); do
    sleep 15; WAIT_S=$((WAIT_S + 15))
    ocr_logcat >"$EV/ocr_poll.txt"
    LAST=$(tail -1 "$EV/ocr_poll.txt")
    log "ocr poll $i (${WAIT_S}s) last ocr line: ${LAST:-<none yet>}"
    if grep -qE "ocr: selftest (PASS|FAIL|aborted)|ocr: download failed" "$EV/ocr_poll.txt"; then
      TERMINAL=$(grep -E "ocr: selftest (PASS|FAIL|aborted)|ocr: download failed" "$EV/ocr_poll.txt" | tail -1)
      log "ocr terminal line after ${WAIT_S}s: $TERMINAL"
      break
    fi
  done
fi
snap ocr_after_wait
ocr_logcat >"$EV/logcat_ocr.txt" || true
log "--- ocr lines (verbatim) ---"
sort -u "$EV/logcat_ocr.txt" 2>/dev/null | tee -a "$EV/results.txt" || true
log "--- end ocr lines ---"

# ---------- 3. Verdict ----------
SENTINEL_OK=0
adb logcat -d 2>/dev/null | grep -qF "$EXPECT_SENTINEL" && SENTINEL_OK=1
SELFTEST_PASS=0; grep -hq "ocr: selftest PASS" "$EV/logcat_ocr.txt" 2>/dev/null && SELFTEST_PASS=1
DET_OK=0; grep -hq "ocr: det done" "$EV/logcat_ocr.txt" 2>/dev/null && DET_OK=1
REC_OK=0; grep -hq "ocr: rec done" "$EV/logcat_ocr.txt" 2>/dev/null && REC_OK=1
FAIL_LINE=$(grep -hE "ocr: (download failed|selftest (FAIL|aborted)|session load failed)" "$EV/logcat_ocr.txt" 2>/dev/null | tail -1)
log "OCR_FLAGS sentinel=$SENTINEL_OK row_tapped=$ROW_TAPPED selftest_pass=$SELFTEST_PASS det=$DET_OK rec=$REC_OK"

VERDICT_DONE=1
if [ "$SELFTEST_PASS" = "1" ] && [ "$DET_OK" = "1" ] && [ "$REC_OK" = "1" ]; then
  log "VERDICT ocr: PASS (model READY, det+rec done, selftest PASS; terminal: $TERMINAL)"
elif [ -n "$FAIL_LINE" ]; then
  log "VERDICT ocr: FAIL (product failure line: $FAIL_LINE)"
elif [ "$ROW_TAPPED" != "1" ]; then
  log "VERDICT ocr: INCONCLUSIVE (selftest row not found; see ocr_settings_try*.png)"
else
  log "VERDICT ocr: INCONCLUSIVE (no selftest terminal line within ${WAIT_S}s; see ocr_poll.txt)"
fi

# Leave the settings list at the top for the next check
# (run #37: this check leaving it at the bottom broke glide).
settings_scroll_to_top "$CX" "$SH" ocr_end
snap ocr_settings_top
