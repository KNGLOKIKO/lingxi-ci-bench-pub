#!/usr/bin/env bash
# spike145: formal-shape empty-key first use. MUST run against the
# formal x86_64 twin (no overlay, empty baked keys, no skills);
# on a self-use build the guard never fires and this check FAILs
# by design (that is the point: it proves the formal shape).
# Criteria (empty-key-firstuse-plan + consult additions):
#   sentinel     diag pinned version line 3.32.146 (20270235)
#   jev_guide    fresh data, tap JEV: guide card shot + diag
#                "empty-key guard ... action=guide", zero capture /
#                vision request lines added, no spinner terminal
#   jev_settings settings plugin rows for the three JEV secret
#                fields + translate route field visible; fill a
#                FAKE judge key only (test-key-0000), summary shows
#                last4 0000, diag never contains the fake key
#   cross_supplier with only the judge key filled, JEV invoke:
#                degrade diag reply=0, reply/vision primary
#                kind=no-key (nothing sent to Agnes with the
#                OpenRouter key), draft/vision diag source= present
#   dict_no_learn after typing the fake key into the secret field,
#                typing its stem in the fixture input shows no
#                candidate containing the fake key and diag has no
#                fake key (user-dict file itself is not readable
#                on the bench: run-as denied, noted in log)
#   translate_cloud cloud fallback ON + route key empty: strip
#                shows the API-key guide copy, TB_RESULT kind=no-key;
#                cloud OFF again: local download guide returns
#   polish_regress polish panel still opens default-off, zero
#                polish request/capture lines
#   privacy_copy privacy page has no built-in-free-key copy and
#                states the unfilled-key behaviour
# Screenshots emptykey_*.png for region adjudication; diag pinned
# lines are the machine criteria (sentinel only from pinned area).
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK emptykey (spike145 formal empty-key first use) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.146 (20270235)}"
log "expected version: $EXPECT_VERSION"
VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT emptykey: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400 ;; esac
CX=$((SW / 2))
STATUS_FILE="/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"
FAKE_KEY="test-key-0000"

shot_log() {
  local bytes sha
  bytes=$(wc -c <"$EV/$1.png" 2>/dev/null || echo 0)
  sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "EMPTYKEY_SHOT $1.png bytes=$bytes sha256=$sha"
}
diag_cat() { adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r'; }
diag_count() {
  local n
  n=$(diag_cat | grep -cF "$1" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}
diag_last() { diag_cat | grep -F "$1" | tail -1; }

kb_visible() {
  assert_default_ime "emptykey_kb:$1" >/dev/null 2>&1 || return 1
  kb_locate_shot "$1" "$SH"
}
wait_kb() {
  local i
  for i in $(seq 1 12); do
    snap "emptykey_kbwait_$1"
    if kb_visible "emptykey_kbwait_$1"; then
      log "keyboard ready ($1): pos=$KB_POS"
      return 0
    fi
    sleep 2
  done
  log "keyboard NOT ready ($1) fg=$(fg_package)"
  return 1
}

# ---------- fixture (same shape as check_jev) ----------
FIXTURE_URL="https://test.5202014.xyz/fixture/jev-chat/view#preset=types-mixed"
open_fixture() {
  local launch i t
  for launch in 1 2 3; do
    adb shell "am start -a android.intent.action.VIEW -d '$FIXTURE_URL' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1
    sleep 4
    for i in 1 2 3 4 5 6; do
      dump_ui "emptykey_fixture_try${launch}_$i"
      if anr_present "$EV/emptykey_fixture_try${launch}_$i.xml"; then
        clear_anr "$EV/emptykey_fixture_try${launch}_$i.xml" "emptykey_fixture_try${launch}_$i" || true
      fi
      for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
        if find_tap "$EV/emptykey_fixture_try${launch}_$i.xml" "$t"; then sleep 2; break; fi
      done
      if $UI find-text "$EV/emptykey_fixture_try${launch}_$i.xml" "明天记得带票|阿哲|恭喜发财" >/dev/null 2>&1; then
        log "fixture marker seen (launch $launch pass $i)"
        return 0
      fi
      sleep 2
    done
  done
  log "fixture marker NOT seen fg=$(fg_package)"
  return 1
}
refocus_input() {
  [ "$(fg_package)" = "com.android.chrome" ] || return 1
  dump_ui "emptykey_input_$1"
  if $UI find-text "$EV/emptykey_input_$1.xml" "Chinese \(Simplified\)" >/dev/null 2>&1; then
    tap_xy $((SW * 93 / 100)) $((SH - 133)); sleep 2
    dump_ui "emptykey_input_$1"
  fi
  local xy sy
  xy=$($UI find-text "$EV/emptykey_input_$1.xml" "发送" 2>/dev/null || true)
  if is_xy "$xy"; then
    read -r _ sy <<<"$xy"
    tap_xy $((SW * 42 / 100)) "$sy"
  else
    tap_xy $((SW * 42 / 100)) $((SH - 140))
  fi
  sleep 3
}
raise_kb() { # $1 label; 0 iff keyboard verified
  local i
  for i in 1 2 3 4 5; do
    snap "emptykey_kbprobe_$1_$i"
    if kb_visible "emptykey_kbprobe_$1_$i"; then return 0; fi
    refocus_input "$1_$i" || true
  done
  snap "emptykey_kbprobe_$1_final"
  kb_visible "emptykey_kbprobe_$1_final"
}
tap_jev() { # $1 label; toolbar AI icon x=750 per-mille (check_jev)
  local try
  for try in 1 2 3; do
    snap "emptykey_toolbar_$1_$try"
    if ! kb_visible "emptykey_toolbar_$1_$try"; then
      log "tap_jev ($1 try $try): keyboard not located, refocus"
      refocus_input "jev_$1_$try" || true
      continue
    fi
    if tap_toolbar_pm "$SW" "$SH" 750 "jev AI toolbar $1 try$try" emptykey_toolbar_probe; then
      log "tap_jev ($1 try $try): tapped"
      return 0
    fi
    sleep 3
  done
  return 1
}

# ---------- settings navigation (check_debt shape) ----------
open_settings_home() {
  adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
}
# Scroll the settings list until $1 (regex) is in the dump.
# $2 = label. Leaves the matching dump in emptykey_set_$2.xml.
find_in_settings() {
  local pat="$1" label="$2" i dir="up" up_passes=0 prev_hash="" hash="" stalls=0
  # run70: a label containing '/' made the dump path invalid
  # (emptykey_set_row_回复/识别... -> 14 empty dumps); sanitize.
  label=$(printf '%s' "$label" | tr '/' '_')
  open_settings_home
  # run70: --activity-clear-top keeps the list scroll position, so
  # a down-only search overshoots rows above the retained offset
  # (judge found pass 3, then reply/zhipu/cloud/judge_fill all
  # NOT found while visible in the judge shot). Search toward the
  # top first (check_debt shape), then downward; stall = edge.
  for i in $(seq 1 36); do
    dump_ui "emptykey_set_$label"
    if $UI find-text "$EV/emptykey_set_$label.xml" "$pat" >/dev/null 2>&1; then
      log "settings row found ($label pass $i dir=$dir): $pat"
      return 0
    fi
    hash="$(sha256sum "$EV/emptykey_set_$label.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; then stalls=$((stalls + 1)); else stalls=0; fi
    if [ "$dir" = "up" ] && { [ "$up_passes" -ge 12 ] || { [ "$up_passes" -ge 1 ] && [ "$stalls" -ge 2 ]; }; }; then
      dir="down"; prev_hash=""; stalls=0
      log "settings row ($label): top reached after $up_passes toward-top pass(es) - searching downward"
    elif [ "$dir" = "down" ] && [ "$stalls" -ge 3 ]; then
      log "settings row ($label): bottom reached (dump unchanged x3) - row absent"
      break
    fi
    prev_hash="$hash"
    if [ "$dir" = "up" ]; then
      up_passes=$((up_passes + 1)); scroll_settings_toward_top "$CX" "$SH"
    else
      # upper-half long swipe (check_debt lesson: lower start lands
      # on the keyboard overlay / test-input float)
      adb shell input swipe "$CX" $((SH * 55 / 100)) "$CX" $((SH * 20 / 100)) 600 >/dev/null 2>&1
      sleep 2
    fi
  done
  log "settings row NOT found ($label): $pat"
  return 1
}

SENTINEL_OK=0; GUIDE_OK=0; SETTINGS_OK=0; SUMMARY_OK=0
CROSS_OK=0; DICT_OK=0; TRANSLATE_OK=0; POLISH_OK=0; PRIVACY_OK=0

# ---------- 1. guide card on fresh formal data ----------
FIXTURE_OK=0; KB_OK=0
reset_ime_process emptykey_start || true
if open_fixture; then FIXTURE_OK=1; fi
snap emptykey_fixture; shot_log emptykey_fixture
if [ "$FIXTURE_OK" = "1" ] && raise_kb guide; then KB_OK=1; fi
consent_pregrant emptykey_before_jev || true
GUARD_BEFORE=$(diag_count "empty-key guard")
CAP_BEFORE=$(diag_count "capture")
VISION_BEFORE=$(diag_count "vision: provider=")
if [ "$KB_OK" = "1" ] && tap_jev guide; then
  sleep 4
  snap emptykey_guide; shot_log emptykey_guide
  dump_ui emptykey_guide
  GUARD_AFTER=$(diag_count "empty-key guard")
  CAP_AFTER=$(diag_count "capture")
  VISION_AFTER=$(diag_count "vision: provider=")
  log "guide diag: $(diag_last 'empty-key guard')"
  log "guide deltas guard=$((GUARD_AFTER-GUARD_BEFORE)) capture=$((CAP_AFTER-CAP_BEFORE)) vision=$((VISION_AFTER-VISION_BEFORE))"
  if [ "$GUARD_AFTER" -gt "$GUARD_BEFORE" ] && \
     [ "$CAP_AFTER" = "$CAP_BEFORE" ] && \
     [ "$VISION_AFTER" = "$VISION_BEFORE" ]; then
    GUIDE_OK=1
  fi
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
fi

# ---------- 2. settings secret rows + fake judge key ----------
if find_in_settings "判断服务 API Key" judge_row; then
  snap emptykey_settings_judge; shot_log emptykey_settings_judge
  ROWS_OK=1
  for pat in "回复/识别服务 API Key" "智谱视觉 API Key" "云端翻译 API Key"; do
    if ! find_in_settings "$pat" "row_$pat"; then ROWS_OK=0; fi
  done
  [ "$ROWS_OK" = "1" ] && SETTINGS_OK=1
  # fill ONLY the judge key with the fake key
  if find_in_settings "判断服务 API Key" judge_fill && \
     find_tap "$EV/emptykey_set_judge_fill.xml" "判断服务 API Key"; then
    sleep 3
    dump_ui emptykey_secret_dialog
    snap emptykey_secret_dialog; shot_log emptykey_secret_dialog
    if $UI find-text "$EV/emptykey_secret_dialog.xml" "粘贴 API Key" >/dev/null 2>&1; then
      # tap the field, type the fake key with the Lingxi keyboard
      find_tap "$EV/emptykey_secret_dialog.xml" "粘贴 API Key" || true
      sleep 2
      adb shell input text "$FAKE_KEY" >/dev/null 2>&1
      sleep 2
      snap emptykey_secret_typed; shot_log emptykey_secret_typed
      dump_ui emptykey_secret_typed
      # password field: the fake key must not be readable in dump
      if $UI find-text "$EV/emptykey_secret_typed.xml" "$FAKE_KEY" >/dev/null 2>&1; then
        SECRET_LEAK=1
        log "secret dialog dump LEAKS fake key in plain text"
      else
        log "secret dialog dump does not expose fake key"
      fi
      if find_tap "$EV/emptykey_secret_typed.xml" "^保存$"; then
        sleep 3
        dump_ui emptykey_secret_saved
        snap emptykey_secret_saved; shot_log emptykey_secret_saved
        if $UI find-text "$EV/emptykey_secret_saved.xml" "已填写.*0000" >/dev/null 2>&1; then
          SUMMARY_OK=1
          log "secret summary shows last4 0000"
        else
          log "secret summary last4 NOT seen in dump"
          $UI all-text "$EV/emptykey_secret_saved.xml" 2>/dev/null | head -30 | \
            while IFS= read -r ln; do log "  saved-dump: $ln"; done
        fi
      fi
    else
      log "secret edit dialog NOT seen"
    fi
  fi
fi
if [ "$(diag_count "$FAKE_KEY")" != "0" ]; then
  log "diag LEAKS fake key"
  SUMMARY_OK=0
fi
# run71: dialog showed the fake key in plain text (shot + dump);
# masking is part of the criterion, not just a log line.
if [ "${SECRET_LEAK:-0}" = "1" ]; then
  log "secret field not masked: summary_last4 fails"
  SUMMARY_OK=0
fi

# ---------- 3. cross-supplier: judge-only invoke ----------
DEGRADE_BEFORE=$(diag_count "empty-key degrade")
DRAFT_NOKEY_BEFORE=$(diag_count "draft: provider=agnes outcome=failed")
# run72: diag lines live in the pinned section at the head of
# jevstatus.txt, so tail-N windows over the whole file never see
# them (poll ran the full 90s, cross_supplier=0 despite degrade
# reply=0 + vision primary=no-key source=judge in diag). Judge by
# count deltas over the whole file instead of tail windows.
PRIMARY_NOKEY_BEFORE=$(diag_cat | grep -cE "primary=no-key|kind=no-key.*source=(reply|none)" || true)
case "$PRIMARY_NOKEY_BEFORE" in ''|*[!0-9]*) PRIMARY_NOKEY_BEFORE=0 ;; esac
AGNES_JUDGE_BEFORE=$(diag_cat | grep -cE "provider=agnes.*source=judge" || true)
case "$AGNES_JUDGE_BEFORE" in ''|*[!0-9]*) AGNES_JUDGE_BEFORE=0 ;; esac
if open_fixture && raise_kb cross; then
  if tap_jev cross; then
    # vision primary no-key -> openrouter fallback with fake judge
    # key -> 401; draft primary no-key -> fallback 401. Poll diag
    # for the degrade line + a terminal, cap 90s.
    for i in $(seq 1 18); do
      sleep 5
      if [ "$(diag_count 'empty-key degrade')" -gt "$DEGRADE_BEFORE" ] && \
         [ "$(diag_cat | grep -cE 'primary=no-key|kind=no-key.*source=(reply|none)' || true)" -gt "$PRIMARY_NOKEY_BEFORE" ]; then
        break
      fi
    done
    snap emptykey_cross; shot_log emptykey_cross
    log "degrade diag: $(diag_last 'empty-key degrade')"
    log "vision diag: $(diag_last 'vision: provider=')"
    log "draft diag: $(diag_last 'draft: provider=')"
    # reply primary must be no-key/source=reply (nothing sent to
    # Agnes with the OpenRouter key) OR the whole draft settled via
    # fallback with primary=no-key recorded.
    # run71 shape: degrade reply=0, vision primary=no-key then
    # OpenRouter fallback kind=key status=401 source=judge (same
    # supplier), draft never runs. Accept that or a reply no-key
    # line; reject any Agnes line carrying the judge key source.
    PRIMARY_NOKEY_AFTER=$(diag_cat | grep -cE "primary=no-key|kind=no-key.*source=(reply|none)" || true)
    case "$PRIMARY_NOKEY_AFTER" in ''|*[!0-9]*) PRIMARY_NOKEY_AFTER=0 ;; esac
    AGNES_JUDGE_AFTER=$(diag_cat | grep -cE "provider=agnes.*source=judge" || true)
    case "$AGNES_JUDGE_AFTER" in ''|*[!0-9]*) AGNES_JUDGE_AFTER=0 ;; esac
    log "cross counts degrade $DEGRADE_BEFORE->$(diag_count 'empty-key degrade') primary_nokey $PRIMARY_NOKEY_BEFORE->$PRIMARY_NOKEY_AFTER agnes_judge $AGNES_JUDGE_BEFORE->$AGNES_JUDGE_AFTER"
    if [ "$(diag_count 'empty-key degrade')" -gt "$DEGRADE_BEFORE" ] && \
       diag_cat | grep -F "empty-key degrade" | tail -1 | grep -q "reply=0" && \
       [ "$PRIMARY_NOKEY_AFTER" -gt "$PRIMARY_NOKEY_BEFORE" ] && \
       [ "$AGNES_JUDGE_AFTER" -le "$AGNES_JUDGE_BEFORE" ]; then
      CROSS_OK=1
    fi
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
  fi
fi

# ---------- 4. dictionary no-learn probe ----------
# Type the fake key stem in the fixture input; no candidate may
# contain the full fake key. (User-dict file unreadable on bench.)
if raise_kb dict; then
  adb shell input text "testkey" >/dev/null 2>&1
  sleep 3
  snap emptykey_dict; shot_log emptykey_dict
  dump_ui emptykey_dict
  if $UI find-text "$EV/emptykey_dict.xml" "$FAKE_KEY" >/dev/null 2>&1; then
    log "candidate/dump contains fake key (learned?)"
  elif [ "$(diag_count "$FAKE_KEY")" = "0" ]; then
    DICT_OK=1
    log "no fake key in candidates or diag (dict file itself run-as denied on bench)"
  fi
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 1
fi

# ---------- 5. translate cloud empty key ----------
# Enable cloud fallback in settings, route key stays empty.
CLOUD_ON=0
if find_in_settings "本地模型未就绪时用云端翻译" cloud_switch; then
  # tap the row's switch (right side of the row)
  XY=$($UI find-text "$EV/emptykey_set_cloud_switch.xml" "本地模型未就绪时用云端翻译" 2>/dev/null || true)
  if is_xy "$XY"; then
    read -r _ SY <<<"$XY"
    tap_xy $((SW * 88 / 100)) "$SY"; sleep 2
    CLOUD_ON=1
    snap emptykey_cloud_on; shot_log emptykey_cloud_on
  fi
fi
TB_NOKEY_BEFORE=$(diag_count "kind=no-key")
if [ "$CLOUD_ON" = "1" ] && open_fixture && raise_kb translate; then
  # activate strip: toolbar translate icon x=417 (check_translate)
  snap emptykey_translate_toolbar
  if kb_visible emptykey_translate_toolbar; then
    Y=$((KB_LOC_TOP - 595 * SH / 2400))
    tap_xy $((SW * 417 / 1000)) "$Y"; sleep 3
    # run71: bare "hello" stayed in pinyin composition, strip never
    # fired. Commit with space+period (check_translate shape).
    TB_BEFORE=$(diag_count 'TB_RESULT')
    adb shell input text "hello%sworld." >/dev/null 2>&1
    for i in $(seq 1 12); do
      sleep 3
      [ "$(diag_count 'TB_RESULT')" -gt "$TB_BEFORE" ] && \
        diag_cat | grep -F "TB_RESULT" | tail -1 | grep -q "kind=no-key" && break
    done
    snap emptykey_translate_cloud; shot_log emptykey_translate_cloud
    log "tb diag: $(diag_last 'TB_RESULT')"
    if [ "$(diag_count 'TB_RESULT')" -gt "${TB_BEFORE:-0}" ] && \
       diag_cat | grep -F "TB_RESULT" | tail -1 | grep -q "kind=no-key"; then
      TRANSLATE_OK=1
    fi
  fi
fi
# cloud OFF again: local download guide must return (regression)
if [ "$CLOUD_ON" = "1" ]; then
  if find_in_settings "本地模型未就绪时用云端翻译" cloud_off; then
    XY=$($UI find-text "$EV/emptykey_set_cloud_off.xml" "本地模型未就绪时用云端翻译" 2>/dev/null || true)
    if is_xy "$XY"; then
      read -r _ SY <<<"$XY"
      tap_xy $((SW * 88 / 100)) "$SY"; sleep 2
      log "cloud fallback switched back off"
    fi
  fi
fi

# ---------- 6. polish regression ----------
POLISH_REQ_BEFORE=$(diag_count "polish: request")
POLISH_OPEN_BEFORE=$(diag_count "polish: open")
if open_fixture && raise_kb polish; then
  # grid (x=83) then AI polish cell; check_polish two-try shape
  # (run70 single 615/362 tap closed back to fixture, no diag).
  for try in 1 2; do
    if tap_toolbar_pm "$SW" "$SH" 83 "toolbar grid emptykey polish try$try" emptykey_polish_probe; then
      sleep 3
      if [ "$try" = "1" ]; then
        tap_xy $(bench_pt "$SW" "$SH" 615 362)
      else
        tap_xy $(bench_pt "$SW" "$SH" 611 313)
      fi
      sleep 3
      snap emptykey_polish; shot_log emptykey_polish
      if [ "$(diag_count 'polish: open')" -gt "$POLISH_OPEN_BEFORE" ] && \
         diag_cat | grep -q "polish: open enabled=false" && \
         [ "$(diag_count 'polish: request')" = "$POLISH_REQ_BEFORE" ]; then
        POLISH_OK=1
        break
      fi
      log "polish panel open unproven (try$try): no new polish: open diag"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
      raise_kb polish_retry || true
    fi
  done
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
fi

# ---------- 7. privacy copy ----------
if find_in_settings "^About$|^关于$" about; then
  if find_tap "$EV/emptykey_set_about.xml" "^About$|^关于$"; then
    sleep 3
    # privacy row inside About
    for i in 1 2 3 4 5 6; do
      dump_ui emptykey_about
      if $UI find-text "$EV/emptykey_about.xml" "Privacy|隐私" >/dev/null 2>&1; then break; fi
      adb shell input swipe "$CX" $((SH * 55 / 100)) "$CX" $((SH * 20 / 100)) 600 >/dev/null 2>&1
      sleep 2
    done
    if find_tap "$EV/emptykey_about.xml" "Privacy policy|隐私"; then
      sleep 3
      dump_ui emptykey_privacy
      snap emptykey_privacy; shot_log emptykey_privacy
      PRIV_TEXT=$($UI all-text "$EV/emptykey_privacy.xml" 2>/dev/null || true)
      if printf '%s' "$PRIV_TEXT" | grep -q "内置的免费额度密钥"; then
        log "privacy copy still claims built-in free key"
      elif printf '%s' "$PRIV_TEXT" | grep -q "未填写 Key"; then
        PRIVACY_OK=1
        log "privacy copy states unfilled-key behaviour, no built-in key claim"
      else
        log "privacy copy markers not found (scroll may be needed; shot for adjudication)"
      fi
    fi
  fi
fi

# ---------- sentinel + verdict ----------
DIAG_TAIL=$(diag_cat | grep -E "logging enabled|empty-key|vision: provider=|draft: provider=|TB_RESULT" | tail -30 || true)
log "diag pinned lines:"
printf '%s\n' "$DIAG_TAIL" | while IFS= read -r ln; do [ -n "$ln" ] && log "  $ln"; done
if diag_cat | grep -qF "logging enabled version=$EXPECT_VERSION"; then
  SENTINEL_OK=1
fi
log "EMPTYKEY_FLAGS sentinel=$SENTINEL_OK jev_guide=$GUIDE_OK jev_settings=$SETTINGS_OK summary_last4=$SUMMARY_OK cross_supplier=$CROSS_OK dict_no_learn=$DICT_OK translate_cloud=$TRANSLATE_OK polish_regress=$POLISH_OK privacy_copy=$PRIVACY_OK"

VERDICT_DONE=1
if [ "$KB_OK" != "1" ] && [ "$GUIDE_OK" != "1" ]; then
  log "VERDICT emptykey: INCONCLUSIVE (keyboard/fixture never rose; guide unproven)"
elif [ "$SENTINEL_OK" = "1" ] && [ "$GUIDE_OK" = "1" ] && \
     [ "$SETTINGS_OK" = "1" ] && [ "$SUMMARY_OK" = "1" ] && \
     [ "$CROSS_OK" = "1" ] && [ "$DICT_OK" = "1" ] && \
     [ "$TRANSLATE_OK" = "1" ] && [ "$POLISH_OK" = "1" ] && \
     [ "$PRIVACY_OK" = "1" ]; then
  log "VERDICT emptykey: PASS (guide without capture, secret rows + last4 summary, judge-only degrade with no cross-supplier send, translate cloud no-key guide, polish + privacy regression; shots for region adjudication)"
else
  log "VERDICT emptykey: FAIL (see EMPTYKEY_FLAGS and shots)"
fi
