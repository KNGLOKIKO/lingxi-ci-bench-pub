#!/usr/bin/env bash
# Entry point run by android-emulator-runner once the emulator is up:
# install the APK, make Lingxi the default IME, then run requested checks.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"
CHECKS="${1:-backspace}"

log "=== lingxi-ci-bench ==="
log "run_id: ${GITHUB_RUN_ID:-local}  checks: $CHECKS"
adb wait-for-device
for _ in $(seq 1 30); do
  [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break
  sleep 2
done
log "device: $(adb shell getprop ro.product.model | tr -d '\r') api=$(adb shell getprop ro.build.version.sdk | tr -d '\r') abi=$(adb shell getprop ro.product.cpu.abi | tr -d '\r')"
if [ -e /dev/kvm ]; then log "host /dev/kvm: present"; else log "host /dev/kvm: ABSENT (software acceleration)"; fi

# Device provisioning (dual-AI consensus, run #4 consultation): mark the
# device provisioned / user setup complete and dismiss the keyguard
# before any test step, so no system setup flow can steal the screen.
# Best effort; failures are non-fatal.
log "--- device provisioning ---"
adb shell settings put global device_provisioned 1 >/dev/null 2>&1
adb shell settings put secure user_setup_complete 1 >/dev/null 2>&1
adb shell wm dismiss-keyguard >/dev/null 2>&1
log "device_provisioned=1 user_setup_complete=1 keyguard dismissed (best effort)"

log "--- install ---"
adb install -r "$ROOT/app.apk" 2>&1 | tee -a "$EV/results.txt"
SETUP_FAIL=0
if adb shell pm list packages 2>/dev/null | tr -d '\r' | grep -q "^package:${PKG}$"; then
  log "package present: $PKG"
else
  log "PACKAGE MISSING after install"
  SETUP_FAIL=1
fi

# --- Wait for IME registration, then enable/set and verify by read-back ---
# Run #1 root cause (timing, NOT a wrong component name): `ime enable` ran
# immediately after install, before InputMethodManagerService had
# registered the freshly installed IME, and failed with "Unknown input
# method ... cannot be enabled for user #0". The component name is proven
# correct against the spike49 x86_64 APK manifest (aapt2 dump xmltree):
#   service com.osfans.trime.ime.core.TrimeInputMethodService,
#   android:permission="android.permission.BIND_INPUT_METHOD",
#   intent-filter action "android.view.InputMethod", meta-data android.view.im
# So: poll `ime list -a` until the id shows up, extract the id from that
# full listing, enable/set, then verify default_input_method by read-back.
EXPECTED_IME_CLS="com.osfans.trime.ime.core.TrimeInputMethodService"
IME_ID=""
IME_WAIT_S=0
if [ "$SETUP_FAIL" = "0" ]; then
  for _ in $(seq 1 40); do
    IME_ID="$(adb shell ime list -a 2>/dev/null | extract_ime_id)"
    [ -n "$IME_ID" ] && break
    sleep 3; IME_WAIT_S=$((IME_WAIT_S + 3))
  done
fi
log "ime registration wait: ${IME_WAIT_S}s (ime_id: ${IME_ID:-<none>})"
if [ -n "$IME_ID" ]; then
  if [ "$IME_ID" = "$PKG/$EXPECTED_IME_CLS" ]; then
    log "ime manifest cross-check: extracted class matches aapt2-verified manifest service"
  else
    log "ime manifest cross-check: WARNING extracted [$IME_ID] != aapt2-verified $PKG/$EXPECTED_IME_CLS - trusting the device listing"
  fi
  adb shell ime enable "$IME_ID" 2>&1 | tee -a "$EV/results.txt"
  adb shell ime set "$IME_ID" 2>&1 | tee -a "$EV/results.txt"
  DEF_NOW=""; DEF_WAIT_S=0
  for _ in $(seq 1 15); do
    DEF_NOW="$(adb shell settings get secure default_input_method 2>/dev/null | tr -d '\r')"
    [ "$DEF_NOW" = "$IME_ID" ] && break
    sleep 2; DEF_WAIT_S=$((DEF_WAIT_S + 2))
  done
  log "default_input_method: ${DEF_NOW:-<empty>} (verify wait ${DEF_WAIT_S}s)"
  [ "$DEF_NOW" = "$IME_ID" ] || SETUP_FAIL=1
else
  SETUP_FAIL=1
fi
if [ "$SETUP_FAIL" = "1" ]; then
  adb shell ime list -a >"$EV/ime_list_all.txt" 2>/dev/null || true
  adb shell dumpsys input_method >"$EV/dumpsys_input_method.txt" 2>/dev/null || true
  log "SETUP_FAIL: Lingxi is not the verified default IME (ime_id=${IME_ID:-none}); evidence saved: ime_list_all.txt, dumpsys_input_method.txt; checks will still run"
fi
# --- Complete the Lingxi first-run wizard (deploy Rime data) ---
# Run #2 root cause: MainActivity opens a first-run wizard
#   "Step 1 / Choose how Lingxi stores Rime data / Sync from external
#    storage / Use app-specific storage / SELECT EXTERNAL DATA FOLDER...
#    / NEXT"          (wording verbatim from run #2 diag_text.txt)
# Until the wizard is finished, Rime data is not deployed and the
# settings home - including the "View JevLog (diagnostics)" row - is
# unreachable, so walk it here, before any check runs: pick
# "Use app-specific storage", tap Next (and any later Next/Done),
# then poll until the settings home is actually showing. Deployment
# after Next can take a while; the elapsed time is logged either way,
# and a stuck wizard leaves its dump + visible texts as evidence.
# Run #3 root cause: Pixel Launcher ANR'd ("Pixel Launcher isn't
# responding", Wait / Close app) and sat on screen for the whole 245s
# loop while the script dumped the same dialog 45 times without ever
# tapping Wait/Close app. Every pass now checks for the ANR dialog
# first and clears it before touching wizard targets.
# Run #4 root cause (CORRECTED wording - the fix-3 note below was
# WRONG, it relied on a synthetic dump): the real wizard button text
# is "NEXT" (R.string.setup__next), resource-id
# com.lingxi.inputmethod:id/next_button, verified from run #4
# wizard_fail.xml. Text matching is now case-insensitive AND the Next
# tap prefers the resource-id, which is immune to wording case.
# Synthetic dumps must never be used as evidence for button wording.
WIZARD_DONE=0
WIZARD_ELAPSED=0
ANR_SEEN=0
# Stuck detection: consecutive passes that perform no tap AND leave the
# dump byte-identical. Run #4 burned 208s in 43 identical passes.
# Any tap resets the counter (a tap is progress even if the screen has
# not updated yet); 3 consecutive no-tap identical passes = STUCK.
PREV_WIZ_SHA=""
WIZ_SAME=0
WIZ_TAPPED=0
if adb shell pm list packages 2>/dev/null | tr -d '\r' | grep -q "^package:${PKG}$"; then
  log "--- lingxi first-run wizard ---"
  # Clear any ANR dialog already on screen before launching MainActivity,
  # so the wizard has a live launcher to appear over.
  dump_ui pre_wizard
  log "wizard: foreground before launch: $(fg_package)"
  if anr_present "$EV/pre_wizard.xml"; then
    ANR_SEEN=1
    log "LAUNCHER_ANR (pre-wizard): ANR dialog present before MainActivity launch"
    save_anr_evidence "$EV/pre_wizard.xml" "pre_wizard"
    clear_anr "$EV/pre_wizard.xml" "pre_wizard" || log "LAUNCHER_ANR (pre-wizard): dialog still present after clear attempt"
  fi
  # Run #32: the wizard stalled behind a Launcher ANR with the
  # "No notification permission" dialog queued underneath, and the walk
  # gave up after a single Close app. Two bench-side hardenings:
  # (a) pre-grant POST_NOTIFICATIONS (runtime permission, API 33+) so the
  #     notification dialog never appears at all - the bench needs no
  #     notifications; the in-loop CANCEL tap below stays as a fallback
  #     for builds that ask through another path;
  # (b) ANR recovery no longer gives up after one Close app: Wait at most
  #     twice, then Close app + relaunch MainActivity and KEEP walking,
  #     up to 3 Close-app cycles within a 360s wizard budget.
  adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS >/dev/null 2>&1
  log "wizard: POST_NOTIFICATIONS pre-granted (best effort, run #32 hardening)"
  adb shell am start -W -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  WIZ_T0=$(date +%s)
  ANR_WAITS=0
  ANR_CLOSED=0
  STORAGE_TAPPED=0
  WIZ_RELAUNCHES=0
  WIZ_SUBPAGE_BACKS=0
  for i in $(seq 1 75); do
    if [ $(( $(date +%s) - WIZ_T0 )) -ge 360 ]; then
      log "WIZARD_BUDGET: 360s wizard budget exhausted on pass $i; abandoning wizard walk"
      break
    fi
    dump_ui "wizard_try$i"
    # Stuck detection (see header comment): only counts passes where
    # nothing was tapped and the dump is byte-identical to the previous
    # pass. A tap resets the counter; a changed dump resets it too.
    CUR_SHA="$(sha256sum "$EV/wizard_try$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ -n "$CUR_SHA" ] && [ "$CUR_SHA" = "$PREV_WIZ_SHA" ] && [ "$WIZ_TAPPED" = "0" ]; then
      WIZ_SAME=$((WIZ_SAME + 1))
    else
      WIZ_SAME=0
    fi
    PREV_WIZ_SHA="$CUR_SHA"
    WIZ_TAPPED=0
    if [ "$WIZ_SAME" -ge 3 ]; then
      log "WIZARD_STUCK: dump unchanged for $((WIZ_SAME + 1)) consecutive no-tap passes (pass $i); abandoning wizard walk"
      break
    fi
    if anr_present "$EV/wizard_try$i.xml"; then
      ANR_SEEN=1
      log "LAUNCHER_ANR (wizard pass $i): ANR dialog on screen"
      save_anr_evidence "$EV/wizard_try$i.xml" "wizard_try$i"
      if [ "$ANR_WAITS" -lt 2 ]; then
        if find_tap "$EV/wizard_try$i.xml" "Wait"; then
          ANR_WAITS=$((ANR_WAITS + 1))
          log "LAUNCHER_ANR (wizard pass $i): tapped Wait ($ANR_WAITS/2)"
          sleep 5
          WIZ_TAPPED=1
          continue
        fi
      fi
      # Run #32: one Close app was not enough - the ANR dialog returned on
      # the next pass and the walk gave up with the wizard undeployed.
      # Close app kills the launcher process; relaunch MainActivity and
      # keep walking. Allow up to 3 Close-app cycles (ANR_WAITS resets
      # each cycle); only a dialog surviving all 3 ends the walk.
      if [ "$ANR_CLOSED" -lt 3 ]; then
        if find_tap "$EV/wizard_try$i.xml" "Close app"; then
          ANR_CLOSED=$((ANR_CLOSED + 1))
          ANR_WAITS=0
          STORAGE_TAPPED=0
          log "LAUNCHER_ANR (wizard pass $i): tapped Close app ($ANR_CLOSED/3), relaunching MainActivity and continuing wizard walk"
          sleep 3
          adb shell am start -W -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
          sleep 3
          WIZ_TAPPED=1
          continue
        fi
      fi
      log "LAUNCHER_ANR (wizard pass $i): dialog persists after $ANR_CLOSED Close-app cycle(s); giving up wizard walk"
      break
    fi
    if is_settings_home "$EV/wizard_try$i.xml"; then
      WIZARD_DONE=1
      log "wizard: settings home reached on pass $i"
      break
    fi
    # Notification-permission dialog (run #8 real dump): after storage +
    # Next, setup can stop on "No notification permission" with
    # CANCEL (android:id/button2, clickable) / GRANT PERMISSION
    # (android:id/button1). The bench does not need notifications, so
    # tap CANCEL through find_tap (ancestor resolution included) and
    # keep walking the wizard instead of declaring WIZARD_STUCK.
    if $UI find-text "$EV/wizard_try$i.xml" "No notification permission" >/dev/null 2>&1; then
      # Direct tap on the dialog's CANCEL: text first, then the dialog
      # button resource-id (android:id/button2) as wording-proof fallback.
      if find_tap "$EV/wizard_try$i.xml" "^(CANCEL|取消)$" || \
         find_tap_rid "$EV/wizard_try$i.xml" "id/button2"; then
        log "wizard pass $i: notification permission dialog - tapped CANCEL"
        sleep 2
        WIZ_TAPPED=1
        continue
      fi
      log "wizard pass $i: notification permission dialog present but CANCEL not tappable"
    fi
    # Settings-subpage recovery (run #35): the walk can land on a
    # settings subpage (Clipboard) instead of the wizard or the
    # settings home; no Skip/Next target exists there and the walk
    # burned its budget scrolling nothing. Back out to the settings
    # root (bounded, logged) and let the next pass re-judge: home
    # still means wizard done, a wizard page still walks as before.
    # is_settings_home above already claimed the root page, and the
    # marker helper excludes wizard "Step N" pages, so this never
    # Backs out of the wizard itself or off the settings home.
    WIZ_SUBPAGE="$(settings_subpage_marker "$EV/wizard_try$i.xml")"
    if [ -n "$WIZ_SUBPAGE" ] && [ "$WIZ_SUBPAGE_BACKS" -lt 4 ]; then
      WIZ_SUBPAGE_BACKS=$((WIZ_SUBPAGE_BACKS + 1))
      log "wizard pass $i: settings subpage marker=$WIZ_SUBPAGE (not settings home, not wizard page) - pressing Back to root ($WIZ_SUBPAGE_BACKS/4)"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
      sleep 2
      WIZ_TAPPED=1
      continue
    fi
    if [ -n "$WIZ_SUBPAGE" ]; then
      log "wizard pass $i: settings subpage marker=$WIZ_SUBPAGE persists after $WIZ_SUBPAGE_BACKS Back(s); falling through to normal wizard targets"
    fi
    # Skip button (SetupActivity.kt: skipButton.isGone =
    # !modeSetupDone || allDone). CORRECTED (run #4): Skip appears only
    # when the storage mode is chosen AND some later page is still
    # undone. This bench enables + selects the IME before the wizard,
    # so once the storage choice is made allDone is true and Skip is
    # NEVER visible here - run #4's 20-node wizard dump had no Skip
    # node. The branch below is kept only as a safety net for flows
    # without pre-enable/set; do not rely on it.
    if find_tap "$EV/wizard_try$i.xml" "Skip|跳过"; then
      log "wizard pass $i: tapped 'Skip'"
      sleep 1
      dump_ui "wizard_skip$i"
      if find_tap_rid "$EV/wizard_skip$i.xml" "button1"; then
        log "wizard pass $i: confirmed skip dialog (button1)"
        sleep 2
      fi
      WIZ_TAPPED=1
      continue
    fi
    # One tap suffices: the radio label stays on screen after the mode
    # is chosen, so an untracked re-tap would loop on this option forever
    # and the Next tap below would never be reached.
    if [ "$STORAGE_TAPPED" = "0" ] && find_tap "$EV/wizard_try$i.xml" "Use app-specific storage"; then
      STORAGE_TAPPED=1
      log "wizard pass $i: tapped 'Use app-specific storage'"
      sleep 1
      WIZ_TAPPED=1
      continue
    fi
    # Next FIRST by resource-id (immune to wording case), then by text.
    # Real button (run #4 wizard_fail.xml): text="NEXT"
    # resource-id="com.lingxi.inputmethod:id/next_button". On the last
    # wizard page the same button's text becomes "Done" (R.string.done),
    # so the finish branch below is only a fallback for that same node.
    if find_tap_rid "$EV/wizard_try$i.xml" "id/next_button"; then
      log "wizard pass $i: tapped Next (resource-id next_button)"
      sleep 2
      WIZ_TAPPED=1
      continue
    fi
    if find_tap "$EV/wizard_try$i.xml" "Next|下一步"; then
      log "wizard pass $i: tapped 'Next'"
      sleep 2
      WIZ_TAPPED=1
      continue
    fi
    if find_tap "$EV/wizard_try$i.xml" "Finish|Done|Get started|完成|开始使用"; then
      log "wizard pass $i: tapped finish/done"
      sleep 2
      WIZ_TAPPED=1
      continue
    fi
    # MainActivity can die with the launcher (Close app) or never come to
    # the foreground; if nothing wizard-like is on screen and another
    # package is resumed, relaunch and keep walking (bounded, run #32).
    FG_NOW="$(fg_package)"
    if [ "$FG_NOW" != "$PKG" ] && [ "$WIZ_RELAUNCHES" -lt 3 ]; then
      WIZ_RELAUNCHES=$((WIZ_RELAUNCHES + 1))
      STORAGE_TAPPED=0
      log "wizard pass $i: foreground is ${FG_NOW:-<unknown>}, not $PKG; relaunching MainActivity ($WIZ_RELAUNCHES/3)"
      adb shell am start -W -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
      sleep 3
      WIZ_TAPPED=1
      continue
    fi
    sleep 3
  done
  WIZARD_ELAPSED=$(( $(date +%s) - WIZ_T0 ))
  log "wizard: done=$WIZARD_DONE elapsed=${WIZARD_ELAPSED}s anr_seen=$ANR_SEEN"
  if [ "$WIZARD_DONE" = "1" ]; then
    dump_ui wizard_done
    snap wizard_done
    # Deploy evidence (run #5): the wizard can complete while Rime deploy
    # is still running or has silently failed, leaving a blank keyboard.
    # Capture whatever deploy trace logcat holds, plus a best-effort
    # listing of the app's external files dir (may be permission-denied
    # on API 34; the outcome itself is evidence either way).
    # Product logs never contain the word "deploy" (run #6 定性); grep
    # the actual INFO-visible deploy-chain lines instead. Note the
    # product clears logcat when deploy starts, so absence is not proof
    # deploy did not happen.
    adb logcat -d 2>/dev/null | grep -i -E "Rime started on demand|Skip starting rime|maintenance|rime.trime" | tail -50 >"$EV/logcat_deploy.txt" || true
    adb shell ls "/sdcard/Android/data/$PKG/files" >"$EV/rime_dir_listing.txt" 2>&1 || true
    log "deploy evidence: logcat_deploy.txt has $(wc -l <"$EV/logcat_deploy.txt" 2>/dev/null || echo 0) deploy lines; rime_dir_listing.txt saved"
  else
    dump_ui wizard_fail
    snap wizard_fail
    $UI all-text "$EV/wizard_fail.xml" 2>/dev/null >"$EV/wizard_fail_text.txt" || true
    log "WIZARD_FAIL: settings home not reached after ${WIZARD_ELAPSED}s; stuck page visible texts (also in wizard_fail_text.txt):"
    head -30 "$EV/wizard_fail_text.txt" 2>/dev/null | tee -a "$EV/results.txt"
    # Bypass branch choice (recorded explicitly): no adb/intent bypass
    # exists in this build, and the in-UI Skip button was already tried
    # whenever visible above. Gestures still run below for evidence.
    if [ "$ANR_SEEN" = "1" ]; then
      log "WIZARD_BYPASS: none available - ANR blocked the wizard walk; Rime undeployed; gestures will still run for evidence (BENCH_WIZARD_FAIL=1)"
    else
      log "WIZARD_BYPASS: none available - no skip-wizard intent in this build; Rime undeployed; gestures will still run for evidence (BENCH_WIZARD_FAIL=1)"
    fi
  fi
  adb shell input keyevent KEYCODE_HOME >/dev/null 2>&1
else
  log "wizard: skipped - package $PKG not present"
fi
export BENCH_WIZARD_FAIL=$((1 - WIZARD_DONE))
export BENCH_SETUP_FAIL="$SETUP_FAIL"
export BENCH_IME_ID="${IME_ID:-}"

# --- Bench readiness gate (run #32, host changed run #62) ---
# Deploy criterion up front: wizard done (settings home reached) AND a
# real keyboard proven visible in a focused text field. Run #61: the
# Chrome-host gate burned its whole 300s budget - FRE passed, URL bar
# tapped, Ctrl+L, IME re-assert, force-stop retry, frame stuck at the
# 126px strip [0 2274 1080 2400], checks all skipped, and the run60
# kb_locate dual-evidence fix never got to execute. Chrome focus on
# this bench is simply not a reliable readiness host (viewport
# oscillation run56, top input never focused run57, ANR aftermath
# run59/61). Gate host is now the in-app test-input overlay on the
# settings page - the same host visual_panels uses (run57/60: native
# EditText, show() requestFocus+showSoftInput, keyboard proven in the
# host shot). Readiness = overlay marker in dump + kb_locate_shot
# image evidence (blue key cluster + key-letter texture, frame
# corroborates in the log) stable at the same KB_POS twice, 2s
# apart, settings foreground. Frame height alone no longer decides:
# over the overlay the keyboard sits at the screen top and the
# dumpsys frame can read the 126px strip while the keyboard is
# plainly up (run60). Chrome is left to the checks that need it -
# handwriting and jev each launch/focus Chrome themselves.
# This gate is bench readiness only; it does not change any check's
# own PASS/FAIL criteria.
log "--- bench readiness gate ---"
GATE_FRAME=""
GATE_HEIGHT=0
GATE_OK=0
GATE_POS=none
read -r GATE_SW GATE_SH <<<"$(screen_size)"
case "${GATE_SW:-}" in ''|*[!0-9]*) GATE_SW=1080 ;; esac
case "${GATE_SH:-}" in ''|*[!0-9]*) GATE_SH=2400 ;; esac
GATE_T0=$SECONDS
log "readiness gate: host=settings test-input overlay screen ${GATE_SW}x${GATE_SH} criterion=overlay marker + kb_locate stable x2 same pos fg=$PKG budget=240s tries<=3 anr_seen=$ANR_SEEN (run62 host change; Chrome gate retired after run61)"

gate_anr_wait() { # $1=dump basename $2=label $3=max Wait taps; Wait-first, no Close
  local base="$1" label="$2" maxw="${3:-4}" waits=0
  while anr_present "$EV/$base.xml" && [ "$waits" -lt "$maxw" ]; do
    ANR_SEEN=1
    log "LAUNCHER_ANR (readiness gate $label): ANR dialog on screen"
    save_anr_evidence "$EV/$base.xml" "gate_${label}"
    if find_tap "$EV/$base.xml" "Wait"; then
      waits=$((waits + 1))
      log "LAUNCHER_ANR (readiness gate $label): tapped Wait ($waits/$maxw), waiting for recovery"
      sleep 6
    else
      log "LAUNCHER_ANR (readiness gate $label): Wait button not located; waiting 6s"
      sleep 6
    fi
    dump_ui "$base"
  done
  if anr_present "$EV/$base.xml"; then
    log "LAUNCHER_ANR (readiness gate $label): dialog persists after $waits Wait tap(s)"
    return 1
  fi
  [ "$waits" -gt 0 ] && log "LAUNCHER_ANR (readiness gate $label): cleared after $waits Wait tap(s)"
  return 0
}

gate_assert_ime() { # re-enable/set + read-back; log only, never fatal here
  [ -n "${IME_ID:-}" ] || { log "readiness gate: IME_ID empty, cannot re-assert IME"; return 1; }
  adb shell ime enable "$IME_ID" >/dev/null 2>&1
  adb shell ime set "$IME_ID" >/dev/null 2>&1
  local def_now
  def_now="$(adb shell settings get secure default_input_method 2>/dev/null | tr -d '\r')"
  log "readiness gate: IME re-asserted default_input_method=${def_now:-<empty>}"
  [ "$def_now" = "$IME_ID" ]
}

gate_dump() { # $1 = basename; 3 attempts (run58: 1-attempt null-root
  # dumps during overlay/IME animation read as marker absence)
  DUMP_ATTEMPTS=3 dump_ui "$1"
  [ -s "$EV/$1.xml" ] && grep -q '<hierarchy' "$EV/$1.xml"
}

gate_overlay_up() { # $1 = dump basename already taken
  [ -s "$EV/$1.xml" ] && \
    $UI find-text "$EV/$1.xml" "Test input|测试输入" >/dev/null 2>&1 && \
    $UI find-text "$EV/$1.xml" "Type text|输入文本" >/dev/null 2>&1
}

gate_consent_cancel() { # $1 = label; 0 when a consent dialog was cancelled
  # Run #60: a stray tap triggered MediaProjection consent and the
  # unapproved dialog poisoned the jev check. Never leave one up.
  dump_ui "gate_consent_$1"
  if [ -s "$EV/gate_consent_$1.xml" ] && \
     $UI find-text "$EV/gate_consent_$1.xml" "Start recording or casting|Start now" >/dev/null 2>&1; then
    if find_tap "$EV/gate_consent_$1.xml" "^(Cancel|取消)$"; then
      log "readiness gate: consent dialog cancelled ($1, dump tap)"
    else
      tap_xy $((GATE_SW * 270 / 1000)) $((GATE_SH * 665 / 1000))
      log "readiness gate: consent dialog cancelled ($1, geometry Cancel)"
    fi
    sleep 2
    return 0
  fi
  return 1
}

gate_kb_stable() { # $1 = label; kb_locate same pos twice, fg=settings
  local pos1
  [ "$(fg_package)" = "$PKG" ] || { log "readiness gate: kb stable check ($1) fg=$(fg_package) not $PKG"; return 1; }
  snap "gate_kbprobe_$1"
  kb_locate_shot "gate_kbprobe_$1" "$GATE_SH" || return 1
  pos1="$KB_POS"
  sleep 2
  snap "gate_kbprobe_$1"
  if kb_locate_shot "gate_kbprobe_$1" "$GATE_SH" && [ "$KB_POS" = "$pos1" ] && \
     [ "$(fg_package)" = "$PKG" ]; then
    GATE_POS="$KB_POS"
    GATE_FRAME="$(ime_frame_now)"
    GATE_HEIGHT="$(frame_height "$GATE_FRAME")"
    log "readiness gate: keyboard stable over overlay ($1, pos=$GATE_POS frame=[$GATE_FRAME] height=${GATE_HEIGHT}px - image evidence decides, frame corroborates)"
    return 0
  fi
  log "readiness gate: keyboard NOT stable ($1, pos ${pos1}->${KB_POS:-none} fg=$(fg_package))"
  return 1
}

gate_ensure_kb() { # $1 = label; focus overlay field until kb stable
  local i xy xy_y
  for i in 1 2 3 4; do
    gate_kb_stable "${1}_$i" && return 0
    gate_dump "gate_focus_${1}_$i" || true
    if anr_present "$EV/gate_focus_${1}_$i.xml"; then
      gate_anr_wait "gate_focus_${1}_$i" "focus_$1" 3 || true
      continue
    fi
    xy=$($UI find-text "$EV/gate_focus_${1}_$i.xml" "Type text|输入文本" 2>/dev/null || true)
    if is_xy "$xy"; then
      xy_y=${xy##* }
      if [ "$xy_y" -lt $((GATE_SH * 55 / 100)) ]; then
        # Run #58: field lifted above mid-screen = IME inset already
        # pushed the overlay up; re-tapping only churns focus.
        log "readiness gate: overlay field already lifted (centre $xy) - inset present, NO retap, waiting ($1 try $i)"
        sleep 4
        continue
      fi
      # shellcheck disable=SC2086
      tap_xy $xy
      log "readiness gate: tapped overlay field at $xy ($1 try $i fg=$(fg_package))"
    elif gate_overlay_up "gate_focus_${1}_$i"; then
      # Overlay field centre measured run55 (y2125..2255/2400, kb down).
      tap_xy $((GATE_SW / 2)) $((GATE_SH * 912 / 1000))
      log "readiness gate: tapped overlay field geometry $((GATE_SW / 2)),$((GATE_SH * 912 / 1000)) ($1 try $i)"
    else
      log "readiness gate: overlay field not in dump ($1 try $i fg=$(fg_package)) - no blind tap"
    fi
    sleep 4
  done
  gate_kb_stable "${1}_final"
}

gate_settings_root() { # 0 when settings home confirmed in dump
  local i
  for i in 1 2 3 4 5 6; do
    adb shell cmd statusbar collapse >/dev/null 2>&1
    adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
    sleep 4
    gate_dump "gate_root$i" || true
    if anr_present "$EV/gate_root$i.xml"; then
      log "LAUNCHER_ANR (readiness gate settings pass $i)"
      gate_anr_wait "gate_root$i" "root$i" 3 || true
      continue
    fi
    if gate_overlay_up "gate_root$i"; then
      log "readiness gate: test overlay already up over settings (pass $i)"
      return 0
    fi
    if is_settings_home "$EV/gate_root$i.xml"; then
      log "readiness gate: settings home confirmed (pass $i fg=$(fg_package))"
      return 0
    fi
    log "readiness gate: settings root pass $i not confirmed (fg=$(fg_package))"
    # Back only while our own package is foreground (run53 leak rule).
    if [ "$(fg_package)" = "$PKG" ]; then
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
      sleep 2
    fi
  done
  log "readiness gate: settings home NOT confirmed after 6 passes (fg=$(fg_package))"
  return 1
}

# (1) Launcher/system recovery wait after wizard ANR: poll foreground
# + ANR dialog for up to 60s; Wait-tap any dialog; require two
# consecutive non-ANR polls with a sane foreground before the host.
if [ "$ANR_SEEN" = "1" ]; then
  log "readiness gate: ANR seen in wizard; waiting for launcher recovery (<=60s)"
  gate_rec_stable=0
  for gate_rec in $(seq 1 12); do
    dump_ui gate_recovery
    if anr_present "$EV/gate_recovery.xml"; then
      gate_rec_stable=0
      gate_anr_wait gate_recovery recovery 2 || true
      continue
    fi
    gate_fg="$(fg_package)"
    if [ -n "$gate_fg" ]; then
      gate_rec_stable=$((gate_rec_stable + 1))
      log "readiness gate: recovery poll $gate_rec fg=$gate_fg stable=$gate_rec_stable/2"
      [ "$gate_rec_stable" -ge 2 ] && break
    else
      gate_rec_stable=0
      log "readiness gate: recovery poll $gate_rec fg=<none>"
    fi
    sleep 5
  done
fi

# (2) Overlay-host tries.
consent_pregrant readiness_gate
for gate_try in 1 2 3; do
  [ "$GATE_OK" = "1" ] && break
  if [ $((SECONDS - GATE_T0)) -ge 240 ]; then
    log "readiness gate: 240s budget exhausted before try $gate_try"
    break
  fi
  gate_assert_ime || true
  # Already up (wizard left settings, or a previous try raised it)?
  if [ "$(fg_package)" = "$PKG" ]; then
    gate_dump "gate_host_try$gate_try" || true
    if gate_overlay_up "gate_host_try$gate_try"; then
      log "readiness gate: overlay already up (try $gate_try)"
      if gate_ensure_kb "host$gate_try"; then GATE_OK=1; break; fi
      log "readiness gate: overlay up but keyboard not stable (try $gate_try) - dismissing overlay to reopen clean"
      # TestInputPanel.show() early-returns while visible without
      # requestFocus/showSoftInput (run58); close it so the next
      # open is a real show(). Backs guarded to our package; first
      # back may only hide the keyboard, second dismisses overlay.
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
      gate_dump "gate_host_dismiss$gate_try" || true
      if gate_overlay_up "gate_host_dismiss$gate_try" && [ "$(fg_package)" = "$PKG" ]; then
        adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
      fi
    fi
  fi
  # Keyboard already visible over settings: never tap the top-bar
  # icon coordinate - it lands on the keyboard toolbar (run60
  # consent trigger). Stable image evidence is readiness itself.
  snap "gate_kbcheck$gate_try"
  if [ "$(fg_package)" = "$PKG" ] && kb_locate_shot "gate_kbcheck$gate_try" "$GATE_SH"; then
    log "readiness gate: keyboard already visible over settings (try $gate_try pos=$KB_POS) - no icon tap"
    if gate_kb_stable "already$gate_try"; then GATE_OK=1; break; fi
  fi
  gate_settings_root || true
  gate_dump "gate_host_preroot$gate_try" || true
  if gate_overlay_up "gate_host_preroot$gate_try"; then
    # Overlay survived dismissal / root relaunch: scrolling or the
    # icon tap would land on the overlay/keyboard. Judge directly.
    log "readiness gate: overlay up after settings root (try $gate_try) - no scroll/icon tap"
    if gate_ensure_kb "root$gate_try"; then GATE_OK=1; break; fi
    log "readiness gate: keyboard not stable over surviving overlay (try $gate_try)"
    continue
  fi
  # Scroll settings list toward top so the top bar is the root bar.
  for gate_scroll in 1 2 3; do
    adb shell input swipe $((GATE_SW / 2)) $((GATE_SH / 3)) $((GATE_SW / 2)) $((GATE_SH * 3 / 4)) 400 >/dev/null 2>&1
    sleep 1
  done
  # Keyboard-icon action (test_input, showAsAction) first;
  # overflow menu entry as the second route (run52 overlay).
  tap_xy $((GATE_SW * 832 / 1000)) $((GATE_SH * 85 / 1000))
  log "readiness gate try $gate_try: tapped test-input keyboard icon at $((GATE_SW * 832 / 1000)),$((GATE_SH * 85 / 1000))"
  sleep 3
  if gate_consent_cancel "try$gate_try"; then
    log "readiness gate try $gate_try: consent dialog was up - cancelled, retrying"
    continue
  fi
  if ! gate_dump "gate_host_open$gate_try"; then
    # Run #58: dump failure is NOT marker absence - overlay may be
    # up with the IME animating. No blind back/overflow; wait,
    # re-dump, and let ensure_kb judge by image evidence.
    log "readiness gate try $gate_try: HOST_DUMP_FAIL after icon tap - overlay state UNKNOWN, no back/overflow, waiting and re-dumping"
    sleep 3
    gate_dump "gate_host_open$gate_try" || true
  fi
  if [ -s "$EV/gate_host_open$gate_try.xml" ] && \
     ! $UI find-text "$EV/gate_host_open$gate_try.xml" "Test input|测试输入" >/dev/null 2>&1; then
    log "readiness gate try $gate_try: overlay marker missing after icon tap (fg=$(fg_package)) - trying overflow menu"
    tap_xy $((GATE_SW - 60)) $((GATE_SH * 85 / 1000)); sleep 2
    gate_dump "gate_host_menu$gate_try" || true
    if find_tap "$EV/gate_host_menu$gate_try.xml" "测试输入|Test input|TestInput"; then
      log "readiness gate try $gate_try: overlay entry tapped from overflow menu"; sleep 2
    else
      log "readiness gate try $gate_try: overlay entry not in overflow menu either"
      if [ "$(fg_package)" = "$PKG" ]; then
        adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
      fi
      continue
    fi
  fi
  gate_dump "gate_host_ready$gate_try" || true
  if [ "$(fg_package)" = "$PKG" ] && gate_overlay_up "gate_host_ready$gate_try"; then
    log "readiness gate: overlay marker seen (try $gate_try fg=settings)"
    if gate_ensure_kb "host$gate_try"; then GATE_OK=1; break; fi
    log "readiness gate: keyboard not stable over overlay (try $gate_try)"
  else
    log "readiness gate try $gate_try: overlay not confirmed (fg=$(fg_package))"
    # Image evidence can still prove readiness if the dump lagged.
    if gate_kb_stable "unconfirmed$gate_try"; then GATE_OK=1; break; fi
  fi
  adb logcat -d 2>/dev/null | grep -E "onWindowShown|onWindowHidden|onStartInput|onFinishInput" | tail -8 | \
    while IFS= read -r gate_ln; do log "readiness gate IMELOG try$gate_try $gate_ln"; done
done
snap gate_keyboard
dump_ui gate_keyboard
if anr_present "$EV/gate_keyboard.xml"; then
  log "LAUNCHER_ANR (readiness gate final): ANR dialog present in gate_keyboard dump"
  save_anr_evidence "$EV/gate_keyboard.xml" gate_final
fi
export BENCH_GATE_FRAME_HEIGHT="$GATE_HEIGHT"
if [ "$GATE_OK" = "1" ]; then
  log "BENCH_GATE: PASS overlay host keyboard kb_locate stable x2 pos=$GATE_POS frame=[${GATE_FRAME}] height=${GATE_HEIGHT}px fg=$PKG; entering checks (Chrome left to checks that need it)"
else
  log "BENCH_GATE: FAIL overlay host keyboard not proven (pos=$GATE_POS frame=[${GATE_FRAME:-<none>}] height=${GATE_HEIGHT}px wizard_done=$WIZARD_DONE anr_seen=$ANR_SEEN elapsed=$((SECONDS - GATE_T0))s); bench-side readiness not met - checks skipped, see gate_keyboard.png"
  adb shell dumpsys input_method >"$EV/dumpsys_input_method_gate.txt" 2>/dev/null || true
  adb shell dumpsys window windows >"$EV/dumpsys_window_gate.txt" 2>/dev/null || true
fi

IFS=',' read -ra LIST <<<"$CHECKS"
for c in "${LIST[@]}"; do
  c="$(echo "$c" | tr -d ' ')"
  [ -z "$c" ] && continue
  if [ "$GATE_OK" != "1" ] && case "$c" in visual|visual_*) true ;; *) false ;; esac; then
    # Visual gate (spike71): no shots, no delivery. A bench that
    # cannot raise the keyboard produces no visual evidence, so
    # visual FAILs here instead of hiding behind INCONCLUSIVE.
    log "VERDICT $c: FAIL (bench readiness gate: overlay-host keyboard not proven pos=$GATE_POS frame height=${GATE_HEIGHT}px, wizard_done=$WIZARD_DONE; no visual evidence collected - no shots, no delivery; see gate_keyboard.png)"
  elif [ "$GATE_OK" != "1" ]; then
    log "VERDICT $c: INCONCLUSIVE (bench readiness gate: overlay-host keyboard not proven pos=$GATE_POS frame height=${GATE_HEIGHT}px, wizard_done=$WIZARD_DONE; check skipped to avoid bench-side idle wait - see gate_keyboard.png)"
  elif [ -f "$ROOT/scripts/check_$c.sh" ]; then
    # Run #53: visual ran into the 50-min job wall at the
    # emoji segment; handwriting/jev never executed and no
    # verdict was written. Per-check timeout keeps one stuck
    # segment from eating the whole run: visual 13 min
    # (its own budget is 780s), others 15 min.
    # Run #54: single visual 840s timed out at 8/13 shots.
    # Split parts each get their own budget so one stuck
    # segment cannot eat the others: kb+settings 480s,
    # overlay 300s, panels 660s (internal budgets 420/240/600).
    # jevlocalfull = jevlocal criteria + full 986 MB download
    # (660s wait cap) + LOCAL generation (240s wait cap):
    # 1800s so the opt-in segment cannot eat the 50-min job
    # wall when dispatched with ocr only.
    case "$c" in
      visual) _tmo=840 ;;
      visual_kb) _tmo=600 ;;
      visual_overlay) _tmo=300 ;;
      visual_panels) _tmo=780 ;;
      jevlocalfull) _tmo=1800 ;;
      *) _tmo=900 ;;
    esac
    log "check $c starting (timeout ${_tmo}s)"
    timeout -k 30 "$_tmo" bash "$ROOT/scripts/check_$c.sh"
    _rc=$?
    if [ "$_rc" = "124" ] || [ "$_rc" = "137" ]; then
      if case "$c" in visual|visual_*) true ;; *) false ;; esac; then
        log "VERDICT $c: FAIL (segment timeout ${_tmo}s killed check; visual evidence incomplete - no shots, no delivery)"
      else
        log "VERDICT $c: INCONCLUSIVE (segment timeout ${_tmo}s killed check; bench-side, later checks still run)"
      fi
    fi
  else
    # A requested check with no script is missing evidence, not a
    # footnote (spike71 visual-gate hardening).
    log "VERDICT $c: FAIL (UNKNOWN CHECK: scripts/check_$c.sh not found; requested evidence was not collected)"
  fi
done

LC_TMP="$(mktemp)"
adb logcat -d >"$LC_TMP" 2>/dev/null || true
split_logcat "$LC_TMP"
rm -f "$LC_TMP"
log "=== bench done ==="
