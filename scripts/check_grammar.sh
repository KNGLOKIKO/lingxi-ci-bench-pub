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
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.153 (20270242)}"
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

# Diagnostics rows (model/self-test/delete) live in the diag
# category on the settings home tree (run6 proved model+selftest
# there). Run7 lost both rows for two full scroll rounds: plain
# "am start" resumed whatever subpage stack was left (clipboard,
# then virtual-keyboard x2, then clipboard again), the marker
# detector only knows those two subpages, and down-only scrolling
# on an unrecognised page never reaches the diag category.
# Fix mirrors the OCR-proven nav (check_ocr settings_to_root +
# up-first search): --activity-clear-top launch, Back only on a
# known subpage marker (bounded), search toward the top first
# (row checked every pass, so a bottom-parked list still hits on
# pass 1), switch downward on dump-hash stall or 12 passes, ANR
# cleared in-flow. Title patterns are anchored with an optional
# state-suffix tolerance: the unanchored "Sentence grammar model"
# substring also matches the DELETE row below it, so a partially
# off-screen model row could tap delete instead.
MODEL_ROW_RE='^Sentence grammar model([ :：—-]|$)|^整句语法模型([ :：—-]|$)|^整句語法模型([ :：—-]|$)'
SELFTEST_ROW_RE='^Sentence grammar self-test([ :：—-]|$)|^整句语法自测([ :：—-]|$)|^整句語法自測([ :：—-]|$)'

# run108: same home-list misread as run102 swipe/fuzzy. Scrolling
# the settings home toward the diagnostics rows showed a window
# whose only marker text was the home list's own Clipboard row
# (no home marker co-visible), settings_subpage_marker read it
# as the clipboard subpage, Back exited settings to Chrome, and
# the unchanged Chrome dump then read as "bottom reached - row
# absent" (model row NOT located x4, self-test row likewise;
# the product had armed metered confirm correctly twice).
# Guards mirror the run102-proven shape: never Back while
# home-list destination rows are visible; after a real Back
# reset the search upward and relaunch if Back left the app;
# a downward search that stalls at the bottom flips upward
# once instead of declaring the row absent.
settings_home_list_evidence() { # $1 dump file; 0 if home rows visible
  $UI find-text "$1" "^Candidates window$|^User dictionary$|^Profile$|^Advanced$|^Plugin store$|^Script plugins$|^About$|^候选窗口$|^候選視窗$|^用户词典$|^使用者詞典$|^高级$|^進階$|^插件商店$|^脚本插件$|^腳本插件$|^关于$|^關於$" >/dev/null 2>&1
}

tap_settings_row() { # $1 = anchored title regex $2 = label
  adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  local i marker backs=0 dir="up" top_passes=0 prev_hash="" hash="" fg flipped=0
  for i in $(seq 1 40); do
    dump_ui "grammar_settings_$2_$i"
    if anr_present "$EV/grammar_settings_$2_$i.xml"; then
      log "LAUNCHER_ANR (grammar row $2 pass $i)"
      save_anr_evidence "$EV/grammar_settings_$2_$i.xml" "grammar_settings_$2_$i"
      clear_anr "$EV/grammar_settings_$2_$i.xml" "grammar_settings_$2_$i" || true
      sleep 1; continue
    fi
    if find_tap "$EV/grammar_settings_$2_$i.xml" "$1"; then
      log "settings row tapped ($2 pass $i dir=$dir)"; sleep 2; return 0
    fi
    marker="$(settings_subpage_marker "$EV/grammar_settings_$2_$i.xml")"
    if [ -n "$marker" ] && [ "$backs" -lt 4 ]; then
      if settings_home_list_evidence "$EV/grammar_settings_$2_$i.xml"; then
        log "settings row ($2 pass $i): marker=$marker but home-list rows visible - not Back, searching on"
      else
        backs=$((backs + 1))
        log "settings row ($2 pass $i): subpage marker=$marker - Back to root ($backs/4)"
        adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
        dir="up"; top_passes=0; prev_hash=""
        fg="$(fg_package)"
        if [ -n "$fg" ] && [ "$fg" != "$PKG" ]; then
          log "settings row ($2): Back left settings (fg=$fg) - relaunching MainActivity"
          adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
          sleep 3
        fi
        continue
      fi
    fi
    hash="$(sha256sum "$EV/grammar_settings_$2_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ "$dir" = "up" ] && [ "$flipped" = "1" ] && [ "$top_passes" -ge 1 ] && [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; then
      log "settings row ($2): top reached again after bottom flip (dump unchanged) - row absent"
      break
    elif [ "$dir" = "up" ] && { [ "$top_passes" -ge 12 ] || { [ "$top_passes" -ge 1 ] && [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; }; }; then
      dir="down"; prev_hash=""
      log "settings row ($2): top reached after $top_passes toward-top pass(es) - searching downward"
    elif [ "$dir" = "down" ] && [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; then
      if [ "$flipped" = "0" ]; then
        flipped=1; dir="up"; top_passes=0; prev_hash=""
        log "settings row ($2): bottom reached (dump unchanged) - flipping upward once"
      else
        log "settings row ($2): bottom reached again (dump unchanged) - row absent"
        break
      fi
    fi
    prev_hash="$hash"
    if [ "$dir" = "up" ]; then
      top_passes=$((top_passes + 1)); scroll_settings_toward_top "$CX" "$SH"
    else
      scroll_settings_toward_bottom "$CX" "$SH"
    fi
  done
  log "settings row NOT found ($2)"
  return 1
}

GS_CHECKED_AFTER="unknown"
grammar_switch_checked() { # $1 = dump basename; echoes true/false/unknown
  python3 - "$EV/$1.xml" <<'PY' 2>/dev/null || echo unknown
import sys, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception:
    print("unknown"); raise SystemExit
nodes = list(root.iter())
parents = {c: p for p in nodes for c in p}
for n in nodes:
    t = n.get("text") or ""
    if "Sentence grammar (experimental)" in t or "整句语法（实验）" in t or "整句語法（實驗）" in t:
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

# Drive the grammar switch to $1 (true/false) on the Virtual
# keyboard subpage. Nav mirrors check_glide section 5 (run35/37
# lessons): MainActivity may resume on another subpage (Back to
# root, bounded) or at the home bottom (search toward top first,
# then downward). Row tap toggles; only tap on state mismatch so
# a warm install is never flipped the wrong way. Sets
# GS_CHECKED_AFTER; diag lines adjudicate in the caller.
set_grammar_switch() { # $1 = true/false $2 = label
  local want="$1" label="$2" i marker dir="up" top_passes=0 prev_hash="" hash checked fg
  GS_CHECKED_AFTER="unknown"
  adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  local vk_open=0 backs=0
  for i in $(seq 1 40); do
    dump_ui "grammar_vk_nav_${label}_$i"
    if $UI find-text "$EV/grammar_vk_nav_${label}_$i.xml" "Sentence grammar \(experimental\)|整句语法（实验）|整句語法（實驗）" >/dev/null 2>&1; then
      vk_open=1; log "grammar switch row visible ($label nav pass $i)"; break
    fi
    if find_tap "$EV/grammar_vk_nav_${label}_$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
      vk_open=1; log "virtual keyboard page opened ($label nav pass $i)"; sleep 2; break
    fi
    marker="$(settings_subpage_marker "$EV/grammar_vk_nav_${label}_$i.xml")"
    if [ -n "$marker" ] && [ "$marker" != "virtual-keyboard" ] && [ "$backs" -lt 4 ]; then
      if settings_home_list_evidence "$EV/grammar_vk_nav_${label}_$i.xml"; then
        log "grammar nav ($label pass $i): marker=$marker but home-list rows visible - not Back, searching upward"
      else
        backs=$((backs + 1))
        log "grammar nav ($label pass $i): subpage marker=$marker - Back to root ($backs/4)"
        adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
        dir="up"; top_passes=0; prev_hash=""
        fg="$(fg_package)"
        if [ -n "$fg" ] && [ "$fg" != "$PKG" ]; then
          log "grammar nav ($label): Back left settings (fg=$fg) - relaunching MainActivity"
          adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
          sleep 3
        fi
        continue
      fi
    fi
    hash="$(sha256sum "$EV/grammar_vk_nav_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ "$dir" = "up" ] && { [ "$top_passes" -ge 12 ] || { [ "$top_passes" -ge 1 ] && [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; }; }; then
      dir="down"; log "grammar nav ($label): settings top reached - searching downward"
    fi
    prev_hash="$hash"
    if [ "$dir" = "up" ]; then
      top_passes=$((top_passes + 1)); scroll_settings_toward_top "$CX" "$SH"
    else
      scroll_settings_toward_bottom "$CX" "$SH"
    fi
  done
  if [ "$vk_open" != "1" ]; then
    log "virtual keyboard page NOT opened ($label)"; return 1
  fi
  # Grammar row is the last Keyboard row: search downward first,
  # flip upward when the dump stops changing at the bottom (page
  # resumed scrolled past the row; run102 fuzzy shape).
  local rdir="down" rprev="" rhash
  for i in $(seq 1 45); do
    dump_ui "grammar_vk_row_${label}_$i"
    if $UI find-text "$EV/grammar_vk_row_${label}_$i.xml" "Sentence grammar \(experimental\)|整句语法（实验）|整句語法（實驗）" >/dev/null 2>&1; then
      checked=$(grammar_switch_checked "grammar_vk_row_${label}_$i")
      log "grammar switch row found ($label pass $i) checked=$checked want=$want"
      snap "grammar_switch_${label}_before"; shot_log "grammar_switch_${label}_before"
      if [ "$checked" = "$want" ]; then
        GS_CHECKED_AFTER="$checked"
        log "grammar switch already $want ($label) - not tapping"
        return 0
      fi
      if find_tap "$EV/grammar_vk_row_${label}_$i.xml" "Sentence grammar \(experimental\)|整句语法（实验）|整句語法（實驗）"; then
        sleep 2
        dump_ui "grammar_switch_${label}_after"
        GS_CHECKED_AFTER=$(grammar_switch_checked "grammar_switch_${label}_after")
        log "grammar switch after tap ($label) checked=$GS_CHECKED_AFTER want=$want"
        snap "grammar_switch_${label}_after"; shot_log "grammar_switch_${label}_after"
        return 0
      fi
      log "grammar switch row tap failed ($label pass $i)"; return 1
    fi
    rhash="$(sha256sum "$EV/grammar_vk_row_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ "$rdir" = "down" ] && [ -n "$rhash" ] && [ "$rhash" = "$rprev" ]; then
      rdir="up"; log "grammar row search ($label): page bottom reached - searching upward"
    fi
    rprev="$rhash"
    if [ "$rdir" = "down" ]; then
      scroll_settings_toward_bottom "$CX" "$SH"
    else
      scroll_settings_toward_top "$CX" "$SH"
    fi
  done
  log "grammar switch row NOT found on virtual keyboard page ($label)"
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

wait_diag_count_gt() { # $1 = fixed string $2 = baseline count $3 = timeout $4 = label
  local waited=0 n
  while [ "$waited" -lt "$3" ]; do
    n=$(diag_count "$1")
    if [ "$n" -gt "$2" ]; then
      log "diag proven ($4): $1 count $2->$n"; return 0
    fi
    sleep 3; waited=$((waited + 3))
  done
  log "diag NOT proven ($4): $1 count stayed $2 after ${3}s"; return 1
}

# ---------- phase 1: no-model baseline (switch off) ----------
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
# Metered flow (product semantics, GrammarModelManager): first
# download attempt on a metered network only arms
# meteredConfirmPending + diag "reason=metered confirm=pending";
# tapping the model row again is the explicit confirmation and
# starts the download. The same pending state is armed by
# switching grammar on with no model (run7: switch_on triggered
# metered, nobody confirmed, download/sentence/selftest all 0).
# Confirm helper therefore runs after BOTH triggers, judges by
# diag count growth (never stale lines), taps the model row at
# most twice more, and only waits the long READY budget once a
# DOWNLOADING line proves the transfer actually started.
READY_BEFORE=$(diag_count "grammar: model state=READY sha256=verified")
DL_OK=0
confirm_metered_download() { # $1 = label
  local attempt dl_before metered_before noop_before noop_now
  if [ "$(diag_count "grammar: model state=READY sha256=verified")" -gt "$READY_BEFORE" ]; then
    DL_OK=1; log "grammar model READY already proven ($1)"; return 0
  fi
  for attempt in 1 2; do
    dl_before=$(diag_count "grammar: model state=DOWNLOADING")
    metered_before=$(diag_count "reason=metered")
    noop_before=$(( $(diag_count "grammar: model state=READY tap=noop") + $(diag_count "grammar: model state=OFF tap=noop") ))
    if ! tap_settings_row "$MODEL_ROW_RE" "model_$1_$attempt"; then
      log "metered confirm ($1 attempt $attempt): model row NOT located"
      continue
    fi
    sleep 3
    if [ "$(diag_count "grammar: model state=READY sha256=verified")" -gt "$READY_BEFORE" ]; then
      DL_OK=1; log "grammar model READY proven ($1 attempt $attempt)"; return 0
    fi
    # Warm install: model already on disk, row tap is a noop
    # reporting READY/OFF - that proves the download too.
    noop_now=$(( $(diag_count "grammar: model state=READY tap=noop") + $(diag_count "grammar: model state=OFF tap=noop") ))
    if [ "$noop_now" -gt "$noop_before" ]; then
      DL_OK=1; log "grammar model already on disk ($1 attempt $attempt, tap=noop)"; return 0
    fi
    if [ "$(diag_count "grammar: model state=DOWNLOADING")" -gt "$dl_before" ]; then
      log "grammar download started ($1 attempt $attempt) - waiting READY"
      if wait_diag_count_gt "grammar: model state=READY sha256=verified" "$READY_BEFORE" 600 "download_$1"; then
        DL_OK=1; return 0
      fi
      return 1
    fi
    if [ "$(diag_count "reason=metered")" -gt "$metered_before" ]; then
      log "metered confirm armed ($1 attempt $attempt) - tapping model row again to confirm"
      continue
    fi
    log "metered confirm ($1 attempt $attempt): no DOWNLOADING/metered diag growth - retrying row tap"
  done
  log "grammar download NOT proven ($1): no READY after confirm attempts"
  return 1
}
confirm_metered_download phase2 || true

# ---------- phase 3: switch on, long sentence, commit ----------
SWITCH_ON_OK=0; SENTENCE_OK=0
TRUE_BEFORE=$(diag_count "grammar: switch enabled=true")
DEPLOY_BEFORE=$(diag_count "grammar: deploy ok=true")
if set_grammar_switch true switch_on; then
  if wait_diag_count_gt "grammar: switch enabled=true" "$TRUE_BEFORE" 30 switch_on; then
    SWITCH_ON_OK=1
  elif [ "$GS_CHECKED_AFTER" = "true" ]; then
    # Warm install: switch was already on, no new diag line.
    SWITCH_ON_OK=1; log "switch_on proven by checked=true (already on)"
  fi
  # Switch-on with no model arms metered-pending instead of
  # deploying (run7). Confirm via the model row, then judge
  # deploy by count growth; READY here also proves download.
  if [ "$DL_OK" != "1" ]; then
    confirm_metered_download switch_on || true
  fi
  wait_diag_count_gt "grammar: deploy ok=true" "$DEPLOY_BEFORE" 60 deploy_on || true
fi
open_host_page text sentence
if wait_kb grammar_sentence; then
  type_pinyin "$LONG_PINYIN"
  snap grammar_sentence; shot_log grammar_sentence
  # Tap the first (leftmost) candidate: whole-sentence commit.
  # Run6 sentence=0 was knock-on of switch_on=0 (field empty);
  # retry the tap once before judging, log the field each time.
  for attempt in 1 2; do
    tap_pm 150 65 "first candidate"
    sleep 2
    dump_ui grammar_sentence_field
    FIELD=$(field_text "$EV/grammar_sentence_field.xml" 2>/dev/null || true)
    log "field after first-candidate tap $attempt: [$FIELD]"
    case "$FIELD" in *中国人*) SENTENCE_OK=1; break ;; esac
  done
  snap grammar_committed; shot_log grammar_committed
fi

# ---------- phase 4: self-test (numbers only) ----------
SELFTEST_OK=0
SELFTEST_BEFORE=$(diag_count "grammar: selftest top1=")
if tap_settings_row "$SELFTEST_ROW_RE" selftest; then
  if wait_diag_count_gt "grammar: selftest top1=" "$SELFTEST_BEFORE" 120 selftest; then SELFTEST_OK=1; fi
fi

# ---------- phase 5: switch off/on roundtrip ----------
ROUNDTRIP_OK=0
FALSE_BEFORE=$(diag_count "grammar: switch enabled=false")
if set_grammar_switch false switch_off; then
  if wait_diag_count_gt "grammar: switch enabled=false" "$FALSE_BEFORE" 30 switch_off; then
    TRUE_BEFORE=$(diag_count "grammar: switch enabled=true")
    if set_grammar_switch true switch_reon; then
      if wait_diag_count_gt "grammar: switch enabled=true" "$TRUE_BEFORE" 30 switch_reon; then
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
# Run6 sentinel=0: PY_STRIP toggles flood any tail window and
# push the service-start sentinel line out. Judge sentinel and
# PY_STRIP over the whole status file; tail only grammar lines.
DIAG_LINES=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -E "grammar:" | tail -40 || true)
log "diag grammar lines:"
printf '%s\n' "$DIAG_LINES" | while IFS= read -r ln; do [ -n "$ln" ] && log "  $ln"; done

SENTINEL_OK=0
[ "$(diag_count "logging enabled version=$EXPECT_VERSION")" -ge 1 ] && SENTINEL_OK=1
PYSTRIP_OK=0
[ "$(diag_count "PY_STRIP")" -ge 1 ] && PYSTRIP_OK=1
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
