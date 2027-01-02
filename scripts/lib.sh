#!/usr/bin/env bash
# Shared helpers for the Lingxi CI bench checks.
# Sourced by run_checks.sh and check_*.sh. Not executed directly.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EV="$ROOT/evidence"
mkdir -p "$EV"
UI="python3 $ROOT/scripts/ui.py"
PKG="com.lingxi.inputmethod"

log() { echo "$@" | tee -a "$EV/results.txt" >&2; }
# NOTE: log() must never write to stdout. Several callers capture function
# output with $(...) (locate_key / im_frame / fallback_key); in run #1 the
# log lines landed in the captured "coordinates", and the resulting
# $((BX - 320)) arithmetic on a text token killed the check script with a
# bash arithmetic syntax error before it could write any VERDICT.

dump_ui() { # $1 = basename; saves evidence/$1.xml (empty file on failure)
  # Run #38 root cause: every uiautomator dump during the Chrome
  # phase failed silently (UI never idle), but the fixed remote
  # filename was never deleted, so each pull returned the FIRST
  # dump of the run (blob-identical XML, field stuck at the
  # placeholder) and the check judged a stale screen. Never reuse
  # a stale dump: delete the remote file before each attempt,
  # verify the pulled XML is a real hierarchy, retry bounded
  # (attempt 3 compressed, which skips non-text nodes and can
  # succeed where the full dump cannot), and leave an EMPTY file
  # plus a logged reason when all attempts fail. Callers already
  # treat an empty dump as "not found"; field readers retry.
  local out="$EV/$1.xml" attempt dump_out attempts="${DUMP_ATTEMPTS:-3}"
  case "$attempts" in 1|2|3) ;; *) attempts=3 ;; esac
  : >"$out"
  for attempt in $(seq 1 "$attempts"); do
    adb shell rm -f /sdcard/ci_dump.xml >/dev/null 2>&1
    if [ "$attempt" = "3" ]; then
      dump_out=$(adb shell uiautomator dump --compressed /sdcard/ci_dump.xml 2>&1 | tr -d '\r')
    else
      dump_out=$(adb shell uiautomator dump /sdcard/ci_dump.xml 2>&1 | tr -d '\r')
    fi
    if adb pull /sdcard/ci_dump.xml "$out" >/dev/null 2>&1 && [ -s "$out" ] && grep -q '<hierarchy' "$out"; then
      if [ "$attempt" -gt 1 ]; then
        log "dump_ui ($1): ok on attempt $attempt${dump_out:+ ($dump_out)}"
      fi
      return 0
    fi
    : >"$out"
    log "dump_ui ($1): attempt $attempt failed: ${dump_out:-<no output>}"
    sleep 2
  done
  log "dump_ui ($1): FAILED after $attempts attempts - empty dump, stale file NOT reused (run #38)"
  return 1
}

snap() { # $1 = basename
  adb exec-out screencap -p >"$EV/$1.png" 2>/dev/null || true
}

tap_xy() { adb shell input tap "$1" "$2" >/dev/null 2>&1; }

# Tap the first node matching a text/content-desc regex in a dump,
# resolving to the node's nearest clickable ancestor when the text node
# itself is not clickable (standard Android Preference rows: the title
# TextView is clickable=false, the row LinearLayout is clickable=true).
# $1 = dump file, $2 = regex. Returns 0 if tapped.
# Run #5 lesson: the run #4 strict clickable-only filter over-shot - it
# rejected the "View JevLog (diagnostics)" row for 12 passes because only
# its parent row is clickable. The ancestor rule still rejects the run #4
# "Done" label, which has no clickable ancestor at all (verified against
# the real run #4 / run #5 dumps).
find_tap() {
  local xy
  xy=$($UI find-text-tap "$1" "$2" 2>/dev/null) || return 1
  [ -n "$xy" ] || return 1
  # shellcheck disable=SC2086
  tap_xy $xy
  return 0
}

# Settings-home detection (run #5): the emulator locale is en_US, so the
# settings home shows English section titles; the old pattern only knew
# Chinese markers and never matched, so a completed wizard was misread as
# WIZARD_FAIL. A page is the settings home when it has NO wizard
# "Step N" text AND contains at least one home section marker (either
# language). English markers verified against run #5 wizard_fail.xml
# (= wizard_try7, the real settings home, 31175 B): Appearance /
# Keyboard style / Color scheme editor / Keys & gestures / Schemata /
# User dictionary / Candidates window. Wizard pages always carry a
# "Step N" node, so the no-Step guard keeps Step 2/3 from false-positiving
# on shared words. Chinese markers are carried over from the earlier
# pattern (verified in Chinese-locale runs).
is_settings_home() { # $1 = dump file; 0 if settings home
  local dump="$1"
  [ -f "$dump" ] || return 1
  if $UI find-text "$dump" "Step [0-9]" >/dev/null 2>&1; then
    return 1
  fi
  # Anchored exact rows only (run #112 lesson): unanchored substrings
  # false-positive on subpages - the Virtual keyboard subpage carries
  # "User dictionary and clipboard self-test" and "Keyboard style"
  # style rows, which read as settings home and suppressed the
  # subpage Back in settings_subpage_marker. Same anchored list as
  # check_revoke settings_home_list_evidence (run #113 proven) plus
  # exact home-only rows. Chinese via \u escapes keeps file ASCII.
  $UI find-text "$dump" "^Appearance$|^Keyboard style$|^Color scheme editor$|^Keys & gestures$|^Schemata$|^Candidates window$|^User dictionary$|^Profile$|^Advanced$|^Plugin store$|^Script plugins$|^About$|^View JevLog \\(diagnostics\\)$|^\\u5916\\u89c2$|^\\u6309\\u952e\\u4e0e\\u624b\\u52bf$|^\\u5019\\u9009\\u7a97\\u53e3$|^\\u5019\\u9078\\u8996\\u7a97$|^\\u7528\\u6237\\u8bcd\\u5178$|^\\u4f7f\\u7528\\u8005\\u8a5e\\u5178$|^\\u9ad8\\u7ea7$|^\\u9032\\u968e$|^\\u63d2\\u4ef6\\u5546\\u5e97$|^\\u811a\\u672c\\u63d2\\u4ef6$|^\\u8173\\u672c\\u63d2\\u4ef6$|^\\u5173\\u4e8e$|^\\u95dc\\u65bc$" >/dev/null 2>&1
}

# Settings-subpage detection (run #35): the first-run wizard walk
# ended stuck on the Clipboard settings subpage (wizard done=0),
# and the glide switch search then scrolled that subpage 16 passes
# without ever seeing the "Virtual keyboard" entry. A dump is a
# settings subpage when it is NOT the settings home (home markers
# co-visible with a same-named row, e.g. the Clipboard row on the
# home list, must never read as the subpage), NOT a wizard page
# (no "Step N"), and carries a known subpage title/marker.
# Echoes a short marker label (clipboard / virtual-keyboard),
# empty when not a recognised subpage. Callers Back out to the
# settings root, bounded and logged; criteria elsewhere unchanged.
settings_subpage_marker() { # $1 = dump file; echoes marker or empty
  local dump="$1"
  [ -f "$dump" ] || return 0
  if is_settings_home "$dump"; then
    return 0
  fi
  if $UI find-text "$dump" "Step [0-9]" >/dev/null 2>&1; then
    return 0
  fi
  if $UI find-text "$dump" "^Clipboard$|剪贴板|剪貼板" >/dev/null 2>&1; then
    echo "clipboard"
    return 0
  fi
  if $UI find-text "$dump" "Glide typing|Horizontal candidate style|^Virtual keyboard$|虚拟键盘|虛擬鍵盤" >/dev/null 2>&1; then
    echo "virtual-keyboard"
    return 0
  fi
}

# Settings list scrolling (run #37): a check that runs first can
# leave the settings list scrolled to the bottom (check_ocr taps
# its row near the end), so a later check that only scrolls
# downward never sees entries above it (check_glide VK_OPEN=0,
# switch never enabled). Searches therefore go toward the top
# first, then downward; checks also scroll back to the top when
# done. Toward-top is the reverse of the usual search swipe.
scroll_settings_toward_top() { # $1 = cx, $2 = screen height
  adb shell input swipe "$1" $(($2 / 3)) "$1" $(($2 * 3 / 4)) 400 >/dev/null 2>&1
  sleep 1
}

scroll_settings_toward_bottom() { # $1 = cx, $2 = screen height
  adb shell input swipe "$1" $(($2 * 3 / 4)) "$1" $(($2 / 3)) 300 >/dev/null 2>&1
  sleep 1
}

settings_scroll_to_top() { # $1 = cx, $2 = screen height, $3 = label
  local n
  for n in $(seq 1 12); do
    scroll_settings_toward_top "$1" "$2"
  done
  log "settings scrolled back to top ($3, 12 toward-top swipes)"
}

screen_size() { # echoes "W H"
  adb shell wm size 2>/dev/null | tr -d '\r' | grep -o '[0-9]*x[0-9]*' | head -1 | tr 'x' ' '
}

# True iff $1 looks like "X Y" integer coordinates.
is_xy() { [[ "${1:-}" =~ ^[0-9]+[[:space:]][0-9]+$ ]]; }

# Echo the package of the currently resumed/foreground activity
# (empty string when it cannot be determined). Used to prove an app is
# really in the foreground instead of trusting `am start` exit codes -
# run #2's Chrome attempts all "succeeded" while the launcher stayed up.
fg_package() {
  local line comp
  line="$(adb shell dumpsys activity activities 2>/dev/null | tr -d '\r' \
    | grep -E 'topResumedActivity|ResumedActivity' | head -1)"
  comp="$(printf '%s' "$line" | grep -oE '[A-Za-z0-9_.]+/[A-Za-z0-9_.$]+' | head -1)"
  printf '%s' "${comp%%/*}"
}

# Extract the full IME id for $PKG from `ime list -a` output on stdin.
# The full listing prints each IME's id alone on its own header line
# ("<package>/<class>:"); the indented "mId=..." detail lines carry extra
# fields and are deliberately not matched. No short-list parsing, no
# hardcoded component: the device listing is the ground truth.
extract_ime_id() {
  tr -d '\r' | awk -v pkg="$PKG" '
    {
      line = $0
      sub(/^[[:space:]]+/, "", line)
      if (index(line, pkg "/") == 1) {
        rest = substr(line, length(pkg) + 2)
        sub(/[[:space:]]*:?[[:space:]]*$/, "", rest)
        if (rest != "" && rest !~ /[[:space:]]/) { print pkg "/" rest; exit }
      }
    }'
}

# Tap the first node whose resource-id ends with $2 in a dump,
# resolving to the node's nearest clickable ancestor when the node
# itself is not clickable (same rule as find_tap; see there).
# $1 = dump file, $2 = resource-id suffix. Returns 0 if tapped.
# spike72/run64: kill the IME process between hosts so a stale
# window offset/position from the previous host (gate overlay)
# cannot carry into Chrome. Re-select the IME afterwards; the
# next field tap starts a fresh service/window.
# Echo settings' default_input_method (empty if unreadable).
default_ime_id() {
  adb shell settings get secure default_input_method 2>/dev/null | tr -d '\r' | head -1
}

# Echo the IME id bound to the current input client per
# dumpsys input_method (empty if the field is absent/unparseable;
# callers must not treat empty alone as a foreign IME).
cur_ime_id() {
  adb shell dumpsys input_method 2>/dev/null | tr -d '\r' \
    | grep -oE 'm(Cur|Selected)MethodId=[^[:space:]]+' | head -1 | cut -d= -f2-
}

# Run #81: force-stop + ime set was trusted blind; the keyboard
# that rose in Chrome was Gboard (fg latin after the AI tap) and
# kb_locate's blue-enter probe happily verified it as Lingxi.
# Assert by read-back: default_input_method must equal Lingxi's
# id, re-asserting enable/set with retries; also report the
# currently bound method id. Returns 0 only when default matches
# AND the bound method is Lingxi or unparseable.
assert_default_ime() { # $1 = label
  local _id="${BENCH_IME_ID:-}" _def="" _cur="" _try
  [ -n "$_id" ] || _id=$(adb shell ime list -a 2>/dev/null | extract_ime_id)
  if [ -z "$_id" ]; then
    log "assert_default_ime ($1): Lingxi IME id unknown, default=$(default_ime_id) cur=$(cur_ime_id)"
    return 1
  fi
  for _try in 1 2 3 4 5; do
    _def="$(default_ime_id)"
    [ "$_def" = "$_id" ] && break
    log "assert_default_ime ($1): default=${_def:-<empty>} != $_id - re-asserting (try $_try)"
    adb shell ime enable "$_id" >/dev/null 2>&1
    adb shell ime set "$_id" >/dev/null 2>&1
    sleep 2
  done
  _def="$(default_ime_id)"; _cur="$(cur_ime_id)"
  log "assert_default_ime ($1): default=${_def:-<empty>} cur=${_cur:-<unparsed>} expect=$_id"
  [ "$_def" = "$_id" ] || return 1
  case "$_cur" in ""|"$PKG"/*) return 0 ;; *) return 1 ;; esac
}

reset_ime_process() { # $1 = label
  adb shell am force-stop "$PKG" >/dev/null 2>&1
  sleep 2
  local _id
  _id=$(adb shell ime list -a 2>/dev/null | extract_ime_id)
  if [ -n "$_id" ]; then
    adb shell ime enable "$_id" >/dev/null 2>&1
    adb shell ime set "$_id" >/dev/null 2>&1
  fi
  sleep 2
  log "ime process reset ($1): force-stop $PKG, re-selected ${_id:-unknown}, fg=$(fg_package)"
  # Run #81: verify the re-selection actually stuck (force-stop
  # can make the system fall back to another IME, Gboard there).
  assert_default_ime "reset:$1" || \
    log "ime process reset ($1): WARNING default IME not verified Lingxi after reset"
}

find_tap_rid() {
  local xy
  xy=$($UI find-rid-tap "$1" "$2" 2>/dev/null) || return 1
  [ -n "$xy" ] || return 1
  tap_xy $xy
  return 0
}

# --- System ANR dialog handling -------------------------------------------
# Run #3: Pixel Launcher ANR'd ("Pixel Launcher isn't responding", buttons
# Wait / Close app, package android) and sat on screen for the whole 245s
# wizard loop while the script kept dumping the same dialog. An ANR dialog
# freezes whatever the bench is driving, so every driver loop must check
# for it before tapping its own targets.
anr_present() { # $1 = dump file; 0 if an ANR dialog is on screen
  [ -f "$1" ] && grep -q "isn't responding" "$1"
}

# Save ANR evidence for a dump: visible texts + logcat ANR segment.
# $1 = dump file (already saved), $2 = evidence basename prefix.
save_anr_evidence() {
  $UI all-text "$1" 2>/dev/null >"$EV/$2_anr_text.txt" || true
  adb logcat -d 2>/dev/null | grep -i -E "ANR|am_anr" | tail -100 >"$EV/$2_anr_logcat.txt" || true
}

# Clear an ANR dialog shown in $1 (dump file): tap Wait up to 3 times,
# then Close app as a last resort. $2 = label for logging/evidence.
# Returns 0 when the dialog is gone, 1 when it persists.
clear_anr() {
  local dump="$1" label="${2:-anr}" waits=0
  while anr_present "$dump" && [ "$waits" -lt 3 ]; do
    if find_tap "$dump" "Wait"; then
      waits=$((waits + 1))
      log "LAUNCHER_ANR ($label): tapped Wait ($waits/3)"
      sleep 5
      dump_ui "${label}_anr_wait${waits}"
      dump="$EV/${label}_anr_wait${waits}.xml"
    else
      break
    fi
  done
  if anr_present "$dump"; then
    if find_tap "$dump" "Close app"; then
      log "LAUNCHER_ANR ($label): Wait did not clear it; tapped Close app"
      sleep 3
      dump_ui "${label}_anr_closed"
      dump="$EV/${label}_anr_closed.xml"
    else
      log "LAUNCHER_ANR ($label): could not tap Wait or Close app"
    fi
  fi
  if anr_present "$dump"; then
    log "LAUNCHER_ANR ($label): dialog persists after $waits Wait tap(s) + Close app"
    return 1
  fi
  log "LAUNCHER_ANR ($label): dialog cleared after $waits Wait tap(s)"
  return 0
}

# --- Bench readiness gate helpers (run #32) --------------------------------
# Run #32 root cause: Launcher ANR blocked the wizard, Rime never deployed,
# the IME window stayed a 126px strip, and each of the three checks then
# burned its full keyboard-wait budget (voice alone polled 600s) before
# reporting INCONCLUSIVE. run_checks.sh now probes readiness once, before
# any check: the keyboard frame must reach >=600px in a focused text field
# or the checks are skipped with explicit bench-side INCONCLUSIVE verdicts.
# This gate is bench readiness only; it does not change any check's own
# PASS/FAIL criteria.

# Echo the current InputMethod window frame "x1 y1 x2 y2" (empty on failure).
# Parses `dumpsys window windows` with scripts/imframe.py, the same parser
# the check scripts use; uiautomator dumps never contain IME window nodes.
ime_frame_now() {
  adb shell dumpsys window windows 2>/dev/null | python3 "$ROOT/scripts/imframe.py" 2>/dev/null
}

# Bottom-anchored bench point (run #52): every toolbar/panel/grid
# coordinate was calibrated as per-mille of the 964px reference frame
# (0,1436,1080,2400), but the live frame height varies - 1048px when
# the candidate strip is included (top 1352), 964px without, and it
# translates off-screen (0,2568,1080,3616) while the keyboard hides.
# Per-mille of the live frame therefore taps the candidate strip
# (toolbar y 1420 instead of ~1505, handwriting expand missed 3/3)
# or off-screen entirely (visual grid tap at y=2636). The keyboard
# is bottom-anchored, so map per-mille through the reference frame
# anchored to the screen bottom instead.
# bench_pt SW SH X_PERMILLE Y_PERMILLE -> "X Y" absolute
bench_pt() {
  local ref=$(( $2 * 964 / 2400 ))
  echo "$(( $1 * $3 / 1000 )) $(( $2 - ref + ref * $4 / 1000 ))"
}

# Tap a toolbar icon at x per-mille, y MEASURED from fresh
# screenshots (run55: fixed y=1498 hit Q row when keyboard shifted
# up without autofill strip; measured centres 1373 vs 1495).
# Run #56 root cause: the keyboard position OSCILLATES between the
# two geometries (kb probes alternate blue=0.727 down-position /
# blue_hi=0.369 up-position every ~2s on the bottom-input page),
# so a single measured y is stale by tap time: y=1373 tapped while
# the plate sat at 1495 lands above the IME window on the web page,
# blur hides the keyboard, fg stays Chrome and the next guarded
# back exits Chrome to the launcher. The fixed fallback y=1498 was
# worse: probe failure means no toolbar in the shot at all, and the
# blind tap hit the page body. Now: measure twice 1s apart, tap
# only when both agree within 24px and inside the plausible band;
# otherwise retry once, then SKIP the tap (return 1) - callers
# re-ensure the keyboard and retry, never blind-tap the page.
# $1=SW $2=SH $3=x-permille $4=label $5=probe basename
tap_toolbar_pm() {
  # Run #62: keyboard oscillates between two discrete states
  # 126px apart (candidate strip in/out: blue_top 2090<->1964,
  # toolbar y 1495<->1369). The double-double same-y rule never
  # held, every tap was skipped, panels segment timed out.
  # New rule: same-state recurrence - cluster measured y into
  # (at most) two states; when the CURRENT measure matches a
  # state already seen in this call, tap immediately at the
  # current y (no settle sleeps to go stale). After the tap,
  # verify by screenshot: blue key gone / shifted >200px /
  # consent dialog up = panel transition. No transition means
  # the state flipped under the tap - retry preferring the
  # OTHER state (two-state alternation), max 3 tap attempts.
  local x=$(( $1 * $3 / 1000 )) lo=$(( $2 * 30 / 1000 )) hi=$(( $2 * 700 / 1000 ))
  local attempt measure y d state_a="" state_b="" prefer=""
  local tapped_y pre_top post_top prefer_wait
  for attempt in 1 2 3; do
    tapped_y=""; prefer_wait=0
    for measure in 1 2 3 4 5 6 7 8; do
      snap "$5"
      if kb_locate_shot "$5" "$2"; then y=$((KB_LOC_TOP - 595 * $2 / 2400)); else y=""; fi
      case "$y" in ''|*[!0-9-]*) y="" ;; esac
      if [ -z "$y" ] || [ "$y" -lt "$lo" ] || [ "$y" -gt "$hi" ]; then
        log "toolbar-y measure invalid for $4 attempt $attempt measure $measure: y=${y:-none} band=${lo}-${hi} fg=$(fg_package)"
        sleep 1; continue
      fi
      if [ -z "$state_a" ]; then
        state_a="$y"; log "toolbar-y state A=$y for $4 (attempt $attempt measure $measure)"
        sleep 1; continue
      fi
      d=$(( y - state_a )); [ "$d" -lt 0 ] && d=$(( -d ))
      if [ "$d" -le 24 ]; then
        if [ -n "$prefer" ] && [ "$prefer" != "A" ]; then
          prefer_wait=$((prefer_wait + 1))
          if [ "$prefer_wait" -ge 4 ]; then
            log "toolbar-y prefer $prefer starved 4 measures for $4 - clearing preference, tapping state A y=$y"
            prefer=""; tapped_y="$y"; break
          fi
          log "toolbar-y state A recurred y=$y for $4 but preferring state $prefer - waiting ($prefer_wait/4)"
          sleep 1; continue
        fi
        tapped_y="$y"; break
      fi
      if [ -z "$state_b" ]; then
        state_b="$y"; log "toolbar-y state B=$y for $4 (two-state oscillation, A=$state_a delta=$(( y > state_a ? y - state_a : state_a - y )))"
        sleep 1; continue
      fi
      d=$(( y - state_b )); [ "$d" -lt 0 ] && d=$(( -d ))
      if [ "$d" -le 24 ]; then
        if [ -n "$prefer" ] && [ "$prefer" != "B" ]; then
          prefer_wait=$((prefer_wait + 1))
          if [ "$prefer_wait" -ge 4 ]; then
            log "toolbar-y prefer $prefer starved 4 measures for $4 - clearing preference, tapping state B y=$y"
            prefer=""; tapped_y="$y"; break
          fi
          log "toolbar-y state B recurred y=$y for $4 but preferring state $prefer - waiting ($prefer_wait/4)"
          sleep 1; continue
        fi
        tapped_y="$y"; break
      fi
      log "toolbar-y third state y=$y for $4 (A=$state_a B=$state_b) - ignoring"
      sleep 1
    done
    if [ -z "$tapped_y" ]; then
      log "TOOLBAR_TAP_SKIPPED $4 (no same-state recurrence in 8 measures, A=${state_a:-none} B=${state_b:-none} prefer=${prefer:-any})"
      return 1
    fi
    pre_top="$KB_LOC_TOP"
    log "tapped $4 at $x $tapped_y (attempt $attempt, same-state recurrence, A=$state_a B=${state_b:-none}, x per-mille $3, fg=$(fg_package))"
    tap_xy "$x" "$tapped_y"
    sleep 1
    snap "${5}_after"
    if kb_locate_shot "${5}_after" "$2"; then post_top="$KB_LOC_TOP"; else post_top=""; fi
    if [ -z "$post_top" ]; then
      log "TOOLBAR_TAP_VERIFIED $4 attempt $attempt: blue key gone after tap (panel transition)"
      return 0
    fi
    d=$(( post_top - pre_top )); [ "$d" -lt 0 ] && d=$(( -d ))
    if [ "$d" -gt 200 ]; then
      log "TOOLBAR_TAP_VERIFIED $4 attempt $attempt: blue_top shifted $pre_top->$post_top (panel transition)"
      return 0
    fi
    DUMP_ATTEMPTS=1 dump_ui "${5}_after"
    if [ -s "$EV/${5}_after.xml" ] && grep -qiE "Start now|Start recording" "$EV/${5}_after.xml"; then
      log "TOOLBAR_TAP_VERIFIED $4 attempt $attempt: consent dialog up after tap"
      return 0
    fi
    # No transition: state flipped under the tap or tap landed
    # on candidate strip. Alternate to the other state.
    # Always alternate, even if state B not seen yet: it may
    # appear during the next attempt's measures, and tapping
    # the same state again first defeats the alternation
    # (local sim case2). Prefer-starve clears after 4 waits
    # if the other state never shows.
    d=$(( tapped_y - state_a )); [ "$d" -lt 0 ] && d=$(( -d ))
    if [ "$d" -le 24 ]; then prefer="B"; else prefer="A"; fi
    log "TOOLBAR_TAP_NO_TRANSITION $4 attempt $attempt tapped_y=$tapped_y blue_top $pre_top->$post_top - next prefer=${prefer:-any}"
    sleep 1
  done
  log "TOOLBAR_TAP_SKIPPED $4 (3 tap attempts, no panel transition; A=$state_a B=${state_b:-none})"
  return 1
}

# Run #60 kb evidence, two sources: dumpsys IME frame AND the
# screenshot itself. Over the in-app overlay host the keyboard
# renders at the screen TOP (blue key y748..906/2400), so the
# old bottom-band probes read uniform plate 245 and rejected a
# plainly visible keyboard; frame alone also lies (retained
# hidden frame / off-screen translate / empty parse). Verdict:
# image locate strong (blue cluster + key-letter texture) is
# sufficient, frame_onscreen corroborates; either source alone
# weak = not visible. Sets KB_LOC_* + KB_TOP_EST (estimated
# keyboard top px: blue_bot+152-964 at 2400 reference, scaled)
# and KB_POS top|up|down for stability checks.
KB_TOP_EST=""
kb_locate_shot() { # $1 = shot basename already snapped, $2 = SH
  local out fr frame_ok=0 img_ok=0
  out=$(python3 "$ROOT/scripts/pngprobe.py" --kb-locate "$EV/$1.png" 2>/dev/null)
  KB_LOC_N=$(printf '%s' "$out" | sed -n 's/.*blue_n=\([0-9]*\).*/\1/p')
  KB_LOC_CX=$(printf '%s' "$out" | sed -n 's/.*blue_cx=\([0-9]*\).*/\1/p')
  KB_LOC_TOP=$(printf '%s' "$out" | sed -n 's/.*blue_top=\([0-9]*\).*/\1/p')
  KB_LOC_BOT=$(printf '%s' "$out" | sed -n 's/.*blue_bot=\([0-9]*\).*/\1/p')
  KB_LOC_DARK=$(printf '%s' "$out" | sed -n 's/.*dark_n=\([0-9]*\).*/\1/p')
  fr=$(ime_frame_now)
  frame_onscreen "$fr" "$2" && frame_ok=1
  KB_POS=none
  if [ -n "${KB_LOC_N:-}" ] && [ "$KB_LOC_N" -ge 800 ] && \
     [ -n "${KB_LOC_DARK:-}" ] && [ "$KB_LOC_DARK" -ge 200 ] && \
     [ -n "${KB_LOC_BOT:-}" ] && [ $((KB_LOC_BOT - KB_LOC_TOP)) -ge $((80 * $2 / 2400)) ] && \
     [ $((KB_LOC_BOT - KB_LOC_TOP)) -le $((280 * $2 / 2400)) ]; then
    img_ok=1
    KB_TOP_EST=$((KB_LOC_BOT + 152 * $2 / 2400 - 964 * $2 / 2400))
    [ "$KB_TOP_EST" -lt 0 ] && KB_TOP_EST=0
    if [ "$KB_LOC_BOT" -lt $(( $2 * 55 / 100 )) ]; then KB_POS=top
    elif [ "$KB_LOC_TOP" -ge $(( $2 * 84 / 100 )) ]; then KB_POS=down
    else KB_POS=up; fi
  fi
  log "kb_locate $1: frame=[$fr] frame_ok=$frame_ok img_ok=$img_ok ${out:-<failed>} pos=$KB_POS kb_top_est=${KB_TOP_EST:-none} (need img blue_n>=800+dark>=200, frame corroborates; run60)"
  [ "$img_ok" = "1" ]
}

# Consent pre-grant (run60): a stray toolbar tap during host
# reopen triggered the MediaProjection consent, it was cancelled,
# and the poisoned capture then failed the jev check 12s in
# ("capture unavailable") before its poll could approve. Pre-set
# the appop (best effort, logged) and let callers approve fast.
consent_pregrant() { # $1 = label
  local out1 out2
  out1=$(adb shell appops set --uid "$PKG" PROJECT_MEDIA allow 2>&1 | tr -d '\r')
  out2=$(adb shell cmd appops set "$PKG" PROJECT_MEDIA allow 2>&1 | tr -d '\r')
  log "consent pregrant ($1): appops PROJECT_MEDIA allow uid=[${out1:-ok}] cmd=[${out2:-ok}] (best effort; dialog approval still handled in-flow)"
}

# True iff frame "x1 y1 x2 y2" ($1) lies on a SH-tall screen ($2):
# height 600..1250, top in the lower two-thirds, bottom at the
# screen bottom. Run #52 kb_color: frame (0,2568,1080,3616) while
# hiding passed the old height>=600 test and the colour page's blue
# stripe passed the return-key probe - no keyboard in the shot.
frame_onscreen() {
  local x1 y1 x2 y2
  read -r x1 y1 x2 y2 <<<"${1:-}"
  case "${x1:-}${y1:-}${x2:-}${y2:-}" in *[!0-9]*|"") return 1 ;; esac
  [ $((y2 - y1)) -ge 600 ] && [ $((y2 - y1)) -le 1250 ] &&     [ "$y1" -ge $(( $2 / 3 )) ] && [ "$y1" -lt "$2" ] &&     [ "$y2" -ge $(( $2 - 160 )) ] && [ "$y2" -le $(( $2 + 10 )) ]
}

# Echo the height in px of frame "x1 y1 x2 y2" ($1), 0 when unparsable.
frame_height() {
  local _x1 _y1 _x2 _y2
  read -r _x1 _y1 _x2 _y2 <<<"${1:-}"
  case "${_y1}${_y2}" in *[!0-9]*|"") echo 0 ;; *) echo $((_y2 - _y1)) ;; esac
}

# Split a captured logcat into small keyword segments (run #3: a 12 MB
# logcat.txt cannot be read back through the GitHub API). $1 = logcat
# file captured with `adb logcat -d` (outside $EV). Writes *_logcat.txt
# files plus a tail-capped full log into $EV/logcat.txt.
split_logcat() {
  local lc="$1"
  [ -f "$lc" ] || return 0
  grep -i -E "ime service|onStartInput|onWindowShown|onWindowHidden|inputview-create" "$lc" | tail -100 >"$EV/logcat_ime.txt" || true
  grep -i -E "ANR|am_anr" "$lc" | tail -100 >"$EV/logcat_anr.txt" || true
  # Sentinel from logcat is unreliable (product clears logcat at deploy
  # start); kept for reference only - verdict uses diag page pinned text.
  grep -F "logging enabled" "$lc" | tail -20 >"$EV/logcat_sentinel.txt" || true
  grep -i -E "Rime started on demand|Skip starting rime|maintenance|rime.trime" "$lc" | tail -100 >"$EV/logcat_deploy.txt" || true
  tail -3000 "$lc" >"$EV/logcat.txt" || true
  log "logcat split: logcat_ime.txt / logcat_anr.txt / logcat_sentinel.txt / logcat_deploy.txt + tail-3000 logcat.txt"
}
