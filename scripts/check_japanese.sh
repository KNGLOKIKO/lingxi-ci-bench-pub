#!/usr/bin/env bash
# spike137: JMdict optional download + self-written kana/schema.
# Criteria: (1) stub self-test kana>=1 (kanji=0 when not downloaded);
# (2) download via diagnostics model row -> jmdict READY verified;
# (3) switch on + deploy; (4) self-test kanji>=1 kana>=1;
# (5) switch off/on roundtrip; (6) privacy: no probe text in diag;
# (7) sentinel. Restore: switch off at end.
#       password field typing triggers zero new japanese lines;
#   (7) sentinel version line.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK japanese (spike107 octagram sentence japanese) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.142 (20270231)}"
log "expected version: $EXPECT_VERSION"
VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT japanese: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400 ;; esac
CX=$((SW / 2))
STATUS_FILE="/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"
LONG_PINYIN="watashi"

shot_log() {
  local bytes sha
  bytes=$(wc -c <"$EV/$1.png" 2>/dev/null || echo 0)
  sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "JAPANESE_SHOT $1.png bytes=$bytes sha256=$sha"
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
  local url="data:text/html,<meta name=viewport content=\"width=device-width\"><h1>JAPANESE%48OST</h1><input type=$1 placeholder=JAPANESE%5FINPUT autofocus style=\"display:block;font-size:40px;width:92%;height:250px\">"
  adb shell "am start -a android.intent.action.VIEW -d '$url' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1
  sleep 4
  local i t
  for i in 1 2 3; do
    dump_ui "japanese_host_$2_$i"
    for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
      if find_tap "$EV/japanese_host_$2_$i.xml" "$t"; then sleep 2; break; fi
    done
    if $UI find-text "$EV/japanese_host_$2_$i.xml" "JAPANESE" >/dev/null 2>&1; then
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
# state-suffix tolerance: the unanchored "JMdict dictionary"
# substring also matches the DELETE row below it, so a partially
# off-screen model row could tap delete instead.
MODEL_ROW_RE='^JMdict dictionary([ :：—-]|$)|^JMdict 词典([ :：—-]|$)|^JMdict 詞典([ :：—-]|$)'
SELFTEST_ROW_RE='^Japanese dictionary self-test([ :：—-]|$)|^日语词典自测([ :：—-]|$)|^日語詞典自測([ :：—-]|$)'

# run51: japanese ran first after the readiness gate, whose
# test-input overlay + keyboard cover the lower settings area;
# lib scroll swipes start at 3/4 height (inside the overlay), so
# the list never moved and hash-stall read as "bottom reached".
# Hide keyboard/overlay and reopen settings before searching
# (check_ocr run46 shape), and scroll in the upper band only.
hide_overlay_reopen() { # $1 = label
  # run55: upper-band swipes never moved the settings-home list
  # while the gate test-input overlay was up (dump carries
  # "Test input"); VK subpage without overlay scrolled fine.
  # OCR-proven shape (run46-48): Back only when the overlay is
  # actually in the dump, plain am start reopen (clear-top in
  # run52 exited to launcher), relaunch if launcher seen.
  dump_ui "japanese_hide_$1"
  if $UI find-text "$EV/japanese_hide_$1.xml" "Test input" >/dev/null 2>&1; then
    log "japanese hiding overlay/keyboard before row search ($1)"
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
    adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1; sleep 3
    dump_ui "japanese_hide_${1}_after"
    if $UI find-text "$EV/japanese_hide_${1}_after.xml" "All apps" >/dev/null 2>&1; then
      log "japanese launcher after hide ($1) - relaunching settings"
      adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1; sleep 3
    fi
  fi
}
# Overlay dismissed above, so lib scroll shape (3/4 -> 1/3,
# grammar/ocr-proven) applies again.
scroll_upper_toward_top() { scroll_settings_toward_top "$CX" "$SH"; }
scroll_upper_toward_bottom() { scroll_settings_toward_bottom "$CX" "$SH"; }

tap_settings_row() { # $1 = anchored title regex $2 = label
  adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  hide_overlay_reopen "$2"
  local i marker backs=0 dir="up" top_passes=0 prev_hash="" hash="" stalls=0
  for i in $(seq 1 40); do
    dump_ui "japanese_settings_$2_$i"
    if anr_present "$EV/japanese_settings_$2_$i.xml"; then
      log "LAUNCHER_ANR (japanese row $2 pass $i)"
      save_anr_evidence "$EV/japanese_settings_$2_$i.xml" "japanese_settings_$2_$i"
      clear_anr "$EV/japanese_settings_$2_$i.xml" "japanese_settings_$2_$i" || true
      sleep 1; continue
    fi
    if $UI find-text "$EV/japanese_settings_$2_$i.xml" "All apps" >/dev/null 2>&1; then
      log "settings row ($2 pass $i): launcher seen - relaunching settings"
      adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1; sleep 3; continue
    fi
    if find_tap "$EV/japanese_settings_$2_$i.xml" "$1"; then
      log "settings row tapped ($2 pass $i dir=$dir)"; sleep 2; return 0
    fi
    marker="$(settings_subpage_marker "$EV/japanese_settings_$2_$i.xml")"
    if [ -n "$marker" ] && [ "$backs" -lt 4 ] && [ "$i" -le 2 ]; then
      backs=$((backs + 1))
      log "settings row ($2 pass $i): subpage marker=$marker - Back to root ($backs/4)"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2; continue
    fi
    hash="$(sha256sum "$EV/japanese_settings_$2_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; then stalls=$((stalls + 1)); else stalls=0; fi
    if [ "$dir" = "up" ] && { [ "$top_passes" -ge 12 ] || { [ "$top_passes" -ge 1 ] && [ "$stalls" -ge 3 ]; }; }; then
      dir="down"; prev_hash=""; stalls=0
      log "settings row ($2): top reached after $top_passes toward-top pass(es) - searching downward"
    elif [ "$dir" = "down" ] && [ "$stalls" -ge 3 ]; then
      log "settings row ($2): bottom reached (dump unchanged x3) - row absent"
      break
    fi
    prev_hash="$hash"
    if [ "$dir" = "up" ]; then
      top_passes=$((top_passes + 1)); scroll_upper_toward_top
    else
      scroll_upper_toward_bottom
    fi
  done
  log "settings row NOT found ($2)"
  return 1
}

GS_CHECKED_AFTER="unknown"
japanese_switch_checked() { # $1 = dump basename; echoes true/false/unknown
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
    if "Japanese kanji dictionary (JMdict)" in t or "日语汉字词典（JMdict）" in t or "日語漢字詞典（JMdict）" in t:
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

# Drive the japanese switch to $1 (true/false) on the Virtual
# keyboard subpage. Nav mirrors check_glide section 5 (run35/37
# lessons): MainActivity may resume on another subpage (Back to
# root, bounded) or at the home bottom (search toward top first,
# then downward). Row tap toggles; only tap on state mismatch so
# a warm install is never flipped the wrong way. Sets
# GS_CHECKED_AFTER; diag lines adjudicate in the caller.
set_japanese_switch() { # $1 = true/false $2 = label
  local want="$1" label="$2" i marker dir="up" top_passes=0 prev_hash="" hash checked
  GS_CHECKED_AFTER="unknown"
  adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  hide_overlay_reopen "$label"
  local vk_open=0 backs=0
  for i in $(seq 1 40); do
    dump_ui "japanese_vk_nav_${label}_$i"
    if $UI find-text "$EV/japanese_vk_nav_${label}_$i.xml" "Japanese kanji dictionary \(JMdict\)|日语汉字词典（JMdict）|日語漢字詞典（JMdict）" >/dev/null 2>&1; then
      vk_open=1; log "japanese switch row visible ($label nav pass $i)"; break
    fi
    if find_tap "$EV/japanese_vk_nav_${label}_$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
      vk_open=1; log "virtual keyboard page opened ($label nav pass $i)"; sleep 2; break
    fi
    marker="$(settings_subpage_marker "$EV/japanese_vk_nav_${label}_$i.xml")"
    if [ -n "$marker" ] && [ "$marker" != "virtual-keyboard" ] && [ "$backs" -lt 4 ]; then
      backs=$((backs + 1))
      log "japanese nav ($label pass $i): subpage marker=$marker - Back to root ($backs/4)"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2; continue
    fi
    hash="$(sha256sum "$EV/japanese_vk_nav_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ "$dir" = "up" ] && { [ "$top_passes" -ge 12 ] || { [ "$top_passes" -ge 1 ] && [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; }; }; then
      dir="down"; log "japanese nav ($label): settings top reached - searching downward"
    fi
    prev_hash="$hash"
    if [ "$dir" = "up" ]; then
      top_passes=$((top_passes + 1)); scroll_upper_toward_top
    else
      scroll_upper_toward_bottom
    fi
  done
  if [ "$vk_open" != "1" ]; then
    log "virtual keyboard page NOT opened ($label)"; return 1
  fi
  # Japanese row is the last Keyboard row: scroll the subpage down.
  for i in $(seq 1 60); do
    dump_ui "japanese_vk_row_${label}_$i"
    if $UI find-text "$EV/japanese_vk_row_${label}_$i.xml" "Japanese kanji dictionary \(JMdict\)|日语汉字词典（JMdict）|日語漢字詞典（JMdict）" >/dev/null 2>&1; then
      checked=$(japanese_switch_checked "japanese_vk_row_${label}_$i")
      log "japanese switch row found ($label pass $i) checked=$checked want=$want"
      snap "japanese_switch_${label}_before"; shot_log "japanese_switch_${label}_before"
      if [ "$checked" = "$want" ]; then
        GS_CHECKED_AFTER="$checked"
        log "japanese switch already $want ($label) - not tapping"
        return 0
      fi
      if find_tap "$EV/japanese_vk_row_${label}_$i.xml" "Japanese kanji dictionary \(JMdict\)|日语汉字词典（JMdict）|日語漢字詞典（JMdict）"; then
        sleep 2
        dump_ui "japanese_switch_${label}_after"
        GS_CHECKED_AFTER=$(japanese_switch_checked "japanese_switch_${label}_after")
        log "japanese switch after tap ($label) checked=$GS_CHECKED_AFTER want=$want"
        snap "japanese_switch_${label}_after"; shot_log "japanese_switch_${label}_after"
        return 0
      fi
      log "japanese switch row tap failed ($label pass $i)"; return 1
    fi
    scroll_upper_toward_bottom
  done
  log "japanese switch row NOT found on virtual keyboard page ($label)"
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


# ---------- phase 1: stub self-test ----------
KB_OK=1
SELFTEST_BEFORE=$(diag_count "jmdict: selftest state=")
STUB_OK=0; KANA_OK=0
if tap_settings_row "$SELFTEST_ROW_RE" selftest_stub; then
  if wait_diag_count_gt "jmdict: selftest state=" "$SELFTEST_BEFORE" 120 selftest_stub; then
    LINE=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep "jmdict: selftest state=" | tail -1)
    log "stub selftest line: $LINE"
    case "$LINE" in *"kana=0"*) ;; *"kana="*) KANA_OK=1 ;; esac
    case "$LINE" in *"stub=1"*"kanji=0"*) STUB_OK=1 ;; *"stub=0"*) STUB_OK=1; log "warm install: table already downloaded, stub phase recorded" ;; esac
  fi
fi

# ---------- phase 2: download via model row ----------
READY_BEFORE=$(diag_count "jmdict: model state=READY sha256=verified")
DL_OK=0
confirm_metered_download() {
  local attempt dl_before metered_before noop_before noop_now
  if [ "$(diag_count "jmdict: model state=READY sha256=verified")" -gt "$READY_BEFORE" ]; then DL_OK=1; return 0; fi
  for attempt in 1 2; do
    dl_before=$(diag_count "jmdict: model state=DOWNLOADING")
    metered_before=$(diag_count "jmdict: model state=FAILED reason=metered")
    noop_before=$(( $(diag_count "jmdict: model state=READY tap=noop") + $(diag_count "jmdict: model state=OFF tap=noop") ))
    tap_settings_row "$MODEL_ROW_RE" "model_$attempt" || continue
    sleep 3
    if [ "$(diag_count "jmdict: model state=READY sha256=verified")" -gt "$READY_BEFORE" ]; then DL_OK=1; return 0; fi
    noop_now=$(( $(diag_count "jmdict: model state=READY tap=noop") + $(diag_count "jmdict: model state=OFF tap=noop") ))
    if [ "$noop_now" -gt "$noop_before" ]; then DL_OK=1; log "jmdict table already on disk (tap=noop)"; return 0; fi
    if [ "$(diag_count "jmdict: model state=DOWNLOADING")" -gt "$dl_before" ]; then
      wait_diag_count_gt "jmdict: model state=READY sha256=verified" "$READY_BEFORE" 300 download && DL_OK=1
      return 0
    fi
    if [ "$(diag_count "jmdict: model state=FAILED reason=metered")" -gt "$metered_before" ]; then continue; fi
  done
  return 1
}
confirm_metered_download || true

# ---------- phase 3: switch on ----------
SWITCH_ON_OK=0
TRUE_BEFORE=$(diag_count "jmdict: switch enabled=true")
DEPLOY_BEFORE=$(diag_count "jmdict: deploy ok=true")
if set_japanese_switch true switch_on; then
  if wait_diag_count_gt "jmdict: switch enabled=true" "$TRUE_BEFORE" 30 switch_on; then SWITCH_ON_OK=1
  elif [ "$GS_CHECKED_AFTER" = "true" ]; then SWITCH_ON_OK=1; fi
  if [ "$DL_OK" != "1" ]; then confirm_metered_download || true; fi
  wait_diag_count_gt "jmdict: deploy ok=true" "$DEPLOY_BEFORE" 120 deploy_on || true
fi

# ---------- phase 4: self-test with table ----------
KANJI_OK=0
SELFTEST_BEFORE=$(diag_count "jmdict: selftest state=")
if tap_settings_row "$SELFTEST_ROW_RE" selftest_table; then
  if wait_diag_count_gt "jmdict: selftest state=" "$SELFTEST_BEFORE" 180 selftest_table; then
    LINE=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep "jmdict: selftest state=" | tail -1)
    log "table selftest line: $LINE"
    case "$LINE" in *"kanji=0"*) ;; *"kanji="*) KANJI_OK=1 ;; esac
    case "$LINE" in *"kana=0"*) KANA_OK=0 ;; esac
  fi
fi
snap japanese_settings; shot_log japanese_settings

# ---------- phase 5: switch off/on roundtrip, restore off ----------
ROUNDTRIP_OK=0; RESTORE_OK=0
FALSE_BEFORE=$(diag_count "jmdict: switch enabled=false")
if set_japanese_switch false switch_off; then
  if wait_diag_count_gt "jmdict: switch enabled=false" "$FALSE_BEFORE" 30 switch_off; then
    TRUE_BEFORE=$(diag_count "jmdict: switch enabled=true")
    if set_japanese_switch true switch_reon; then
      wait_diag_count_gt "jmdict: switch enabled=true" "$TRUE_BEFORE" 30 switch_reon && ROUNDTRIP_OK=1
    fi
  fi
fi
FALSE_BEFORE=$(diag_count "jmdict: switch enabled=false")
if set_japanese_switch false restore_off; then
  wait_diag_count_gt "jmdict: switch enabled=false" "$FALSE_BEFORE" 30 restore_off && RESTORE_OK=1
  [ "$GS_CHECKED_AFTER" = "false" ] && RESTORE_OK=1
fi

# ---------- adjudication ----------
DIAG_LINES=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -E "jmdict:" | tail -40 || true)
log "diag jmdict lines:"
printf '%s\n' "$DIAG_LINES" | while IFS= read -r ln; do [ -n "$ln" ] && log "  $ln"; done
SENTINEL_OK=0
[ "$(diag_count "logging enabled version=$EXPECT_VERSION")" -ge 1 ] && SENTINEL_OK=1
VERSION_OK=0
printf '%s' "$DIAG_LINES" | grep -q "version=jmdict-20261223" && VERSION_OK=1
printf '%s' "$DIAG_LINES" | grep -q "v0.2-20180712" && VERSION_OK=0
PRIVACY_OK=1
printf '%s' "$DIAG_LINES" | grep -qw "watashi" && PRIVACY_OK=0
log "JAPANESE_FLAGS sentinel=$SENTINEL_OK stub=$STUB_OK kana=$KANA_OK download=$DL_OK switch_on=$SWITCH_ON_OK kanji=$KANJI_OK roundtrip=$ROUNDTRIP_OK restore=$RESTORE_OK version=$VERSION_OK privacy=$PRIVACY_OK"
VERDICT_DONE=1
if [ "$SENTINEL_OK" = "1" ] && [ "$STUB_OK" = "1" ] && [ "$KANA_OK" = "1" ] && \
   [ "$DL_OK" = "1" ] && [ "$SWITCH_ON_OK" = "1" ] && [ "$KANJI_OK" = "1" ] && \
   [ "$ROUNDTRIP_OK" = "1" ] && [ "$RESTORE_OK" = "1" ] && [ "$VERSION_OK" = "1" ] && [ "$PRIVACY_OK" = "1" ]; then
  log "VERDICT japanese: PASS (stub kana-only, JMdict download READY verified, switch on deploy, kanji candidates via self-test, roundtrip, restore off, diag carries no probe text)"
else
  log "VERDICT japanese: FAIL (sentinel=$SENTINEL_OK stub=$STUB_OK kana=$KANA_OK download=$DL_OK switch_on=$SWITCH_ON_OK kanji=$KANJI_OK roundtrip=$ROUNDTRIP_OK restore=$RESTORE_OK version=$VERSION_OK privacy=$PRIVACY_OK - see JAPANESE_FLAGS)"
fi
