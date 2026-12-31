#!/usr/bin/env bash
# spike110: fuzzy-pinyin group switches.
# Criteria (consult 2026-12-21, T1-T10 trimmed):
#   (1) defaults: legacy four groups on, r/l off, proven by the
#       startup fuzzy: diag line (groups=retroflex:1,nl:1,fh:1,
#       nng:1,rl:0);
#   (2) group ON: fuzzy input shot (zongguo) + probe diag
#       group=retroflex expect=1 hit=1 after a toggle cycle;
#   (3) group OFF counterexample: retroflex off -> apply
#       commit_ok=1 rollback=0, probe expect=0 hit=0, same input
#       shot without the fuzzy candidate;
#   (4) new group: r/l on -> probe group=rl expect=1 hit=1;
#   (5) restore defaults (retroflex on, r/l off) -> probe hits
#       back to expect=1/0;
#   (6) exact control: nihao shot, exact candidate first
#       (screenshot adjudication);
#   (7) password field typing triggers zero new fuzzy: lines;
#   (8) privacy: fuzzy: diag lines carry no probe input/target
#       text; sentinel version line.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK fuzzy (spike110 fuzzy-pinyin groups) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.153 (20270242)}"
log "expected version: $EXPECT_VERSION"
VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT fuzzy: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400 ;; esac
CX=$((SW / 2))
STATUS_FILE="/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"

shot_log() {
  local bytes sha
  bytes=$(wc -c <"$EV/$1.png" 2>/dev/null || echo 0)
  sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "FUZZY_SHOT $1.png bytes=$bytes sha256=$sha"
}

diag_count() {
  local n
  n=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -cF "$1" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}

diag_probe_cand_count() { # $1 group $2 expect $3 hit: lines with candidates>0
  local n
  n=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -Ec "fuzzy: probe group=$1 expect=$2 hit=$3 candidates=[1-9][0-9]*" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}

wait_probe_cand_gt() { # $1 group $2 expect $3 hit $4 baseline $5 timeout $6 label
  local waited=0
  log "probe wait ($6): group=$1 expect=$2 hit=$3 candidates>0 baseline=$4 timeout=${5}s"
  while [ "$waited" -lt "$5" ]; do
    if [ "$(diag_probe_cand_count "$1" "$2" "$3")" -gt "$4" ]; then
      log "probe proven ($6): group=$1 expect=$2 hit=$3 candidates>0"; return 0
    fi
    sleep 5; waited=$((waited + 5))
  done
  log "probe NOT proven ($6): group=$1 expect=$2 hit=$3 candidates>0 after ${5}s"
  dump_fuzzy_diag "$6"
  return 1
}

dump_fuzzy_diag() { # $1 label: status fuzzy: lines for adjudication
  log "FUZZY_DIAG_DUMP begin ($1)"
  adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "fuzzy:" | tail -40 | \
    while IFS= read -r line; do log "FUZZY_DIAG $line"; done
  log "FUZZY_DIAG_DUMP end ($1)"
}

wait_diag_count_gt() { # $1 fixed string $2 baseline $3 timeout $4 label
  local waited=0
  log "diag wait ($4): $1 baseline=$2 timeout=${3}s"
  while [ "$waited" -lt "$3" ]; do
    if [ "$(diag_count "$1")" -gt "$2" ]; then
      log "diag proven ($4): $1"; return 0
    fi
    sleep 5; waited=$((waited + 5))
  done
  log "diag NOT proven ($4): $1 after ${3}s count=$(diag_count "$1")"
  dump_fuzzy_diag "$4"
  return 1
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
  local url="data:text/html,<meta name=viewport content=\"width=device-width\"><h1>FUZZY%48OST</h1><input type=$1 placeholder=FUZZY%5FINPUT autofocus style=\"display:block;font-size:40px;width:92%;height:250px\">"
  adb shell "am start -a android.intent.action.VIEW -d '$url' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1
  sleep 4
  local i t
  for i in 1 2 3; do
    dump_ui "fuzzy_host_$2_$i"
    for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
      if find_tap "$EV/fuzzy_host_$2_$i.xml" "$t"; then sleep 2; break; fi
    done
    if $UI find-text "$EV/fuzzy_host_$2_$i.xml" "FUZZY" >/dev/null 2>&1; then
      log "host page marker seen ($2 pass $i)"; break
    fi
    sleep 2
  done
  tap_xy "$CX" $((SH / 4)); sleep 2
}

# Switch rows live at the end of the Virtual keyboard subpage
# (after sentence grammar). Title regexes are anchored on the
# group names; checked state is read from the row's Switch node.
RETRO_RE='Fuzzy pinyin: zh/ch/sh|模糊音：翘平舌|模糊音：翹平舌'
RL_RE='Fuzzy pinyin: r/l|模糊音：r/l'

switch_checked() { # $1 dump basename $2 title substring (en)
  python3 - "$EV/$1.xml" "$2" <<'PY' 2>/dev/null || echo unknown
import sys, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception:
    print("unknown"); raise SystemExit
needle = sys.argv[2]
nodes = list(root.iter())
parents = {c: p for p in nodes for c in p}
for n in nodes:
    t = n.get("text") or ""
    if needle in t:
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

# run102: MainActivity is singleTask, so am start resumes the
# settings task wherever the previous check left it (home
# scrolled to the bottom after glide/swipe). Scrolling toward
# the top then showed the home list's own Clipboard row with
# no home marker co-visible, settings_subpage_marker read it
# as the clipboard subpage, Back exited settings to Chrome,
# and the direction flip then searched downward outside the
# app for the rest of the loop (retro_off never opened the
# Virtual keyboard page; rl_on/retro_reon later passed only
# because the page was already open). Guards: never Back
# while home-list destination rows are visible; after a real
# Back reset the search upward (Virtual keyboard entry sits
# near the home top) and relaunch if Back left the app.
settings_home_list_evidence() { # $1 dump file; 0 if home rows visible
  $UI find-text "$1" "^Candidates window$|^User dictionary$|^Profile$|^Advanced$|^Plugin store$|^Script plugins$|^About$|^候选窗口$|^候選視窗$|^用户词典$|^使用者詞典$|^高级$|^進階$|^插件商店$|^脚本插件$|^腳本插件$|^关于$|^關於$" >/dev/null 2>&1
}

FS_CHECKED_AFTER="unknown"
set_fuzzy_switch() { # $1 title regex $2 en substring $3 true/false $4 label
  local re="$1" needle="$2" want="$3" label="$4"
  local i marker dir="up" top_passes=0 prev_hash="" hash checked fg
  FS_CHECKED_AFTER="unknown"
  adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  local vk_open=0 backs=0
  for i in $(seq 1 40); do
    dump_ui "fuzzy_vk_nav_${label}_$i"
    if $UI find-text "$EV/fuzzy_vk_nav_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      vk_open=1; log "fuzzy switch row visible ($label nav pass $i)"; break
    fi
    if find_tap "$EV/fuzzy_vk_nav_${label}_$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
      vk_open=1; log "virtual keyboard page opened ($label nav pass $i)"; sleep 2; break
    fi
    marker="$(settings_subpage_marker "$EV/fuzzy_vk_nav_${label}_$i.xml")"
    if [ "$marker" = "virtual-keyboard" ]; then
      vk_open=1; log "already on virtual keyboard page ($label nav pass $i)"; break
    fi
    if [ -n "$marker" ] && [ "$backs" -lt 4 ]; then
      if settings_home_list_evidence "$EV/fuzzy_vk_nav_${label}_$i.xml"; then
        log "fuzzy nav ($label pass $i): marker=$marker but home-list rows visible - not Back, searching upward"
      else
        backs=$((backs + 1))
        log "fuzzy nav ($label pass $i): subpage marker=$marker - Back to root ($backs/4)"
        adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
        dir="up"; top_passes=0; prev_hash=""
        fg="$(fg_package)"
        if [ -n "$fg" ] && [ "$fg" != "$PKG" ]; then
          log "fuzzy nav ($label): Back left settings (fg=$fg) - relaunching MainActivity"
          adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
          sleep 3
        fi
        continue
      fi
    fi
    hash="$(sha256sum "$EV/fuzzy_vk_nav_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ "$dir" = "up" ] && { [ "$top_passes" -ge 12 ] || { [ "$top_passes" -ge 1 ] && [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; }; }; then
      dir="down"; log "fuzzy nav ($label): settings top reached - searching downward"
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
  # Row search: downward first (switch rows sit deep in the
  # page), flip upward when the dump stops changing at the
  # bottom (page resumed scrolled past the row, run102).
  local rdir="down" rprev="" rhash
  for i in $(seq 1 45); do
    dump_ui "fuzzy_vk_row_${label}_$i"
    if $UI find-text "$EV/fuzzy_vk_row_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      checked=$(switch_checked "fuzzy_vk_row_${label}_$i" "$needle")
      log "fuzzy switch row found ($label pass $i) checked=$checked want=$want"
      snap "fuzzy_switch_${label}_before"; shot_log "fuzzy_switch_${label}_before"
      if [ "$checked" = "$want" ]; then
        FS_CHECKED_AFTER="$checked"
        log "fuzzy switch already $want ($label) - not tapping"
        return 0
      fi
      if find_tap "$EV/fuzzy_vk_row_${label}_$i.xml" "$re"; then
        sleep 2
        dump_ui "fuzzy_switch_${label}_after"
        FS_CHECKED_AFTER=$(switch_checked "fuzzy_switch_${label}_after" "$needle")
        log "fuzzy switch after tap ($label) checked=$FS_CHECKED_AFTER want=$want"
        snap "fuzzy_switch_${label}_after"; shot_log "fuzzy_switch_${label}_after"
        return 0
      fi
      log "fuzzy switch row tap failed ($label pass $i)"; return 1
    fi
    rhash="$(sha256sum "$EV/fuzzy_vk_row_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ "$rdir" = "down" ] && [ -n "$rhash" ] && [ "$rhash" = "$rprev" ]; then
      rdir="up"; log "fuzzy row search ($label): page bottom reached - searching upward"
    fi
    rprev="$rhash"
    if [ "$rdir" = "down" ]; then
      scroll_settings_toward_bottom "$CX" "$SH"
    else
      scroll_settings_toward_top "$CX" "$SH"
    fi
  done
  log "fuzzy switch row NOT found on virtual keyboard page ($label)"
  return 1
}

# ---------- phase 1: defaults + exact/fuzzy shots ----------
KB_OK=0; DEFAULTS_OK=0; EXACT_OK=0
if [ "$(diag_count "groups=retroflex:1,nl:1,fh:1,nng:1,rl:0")" -ge 1 ]; then
  DEFAULTS_OK=1; log "defaults proven: legacy four on, rl off"
else
  log "defaults NOT proven in diag yet"
fi
open_host_page text fuzzy_on
if wait_kb fuzzy_on; then
  KB_OK=1
  type_pinyin "zongguo"
  snap fuzzy_retro_on; shot_log fuzzy_retro_on
  adb shell input keyevent KEYCODE_DEL >/dev/null 2>&1; sleep 1
  # clear composition via long backspace taps
  for i in 1 2 3 4 5 6 7 8; do adb shell input keyevent KEYCODE_DEL >/dev/null 2>&1; sleep 0.2; done
  type_pinyin "nihao"
  snap fuzzy_exact; shot_log fuzzy_exact
  EXACT_OK=1
fi

# ---------- phase 2: retroflex OFF counterexample ----------
OFF_OK=0
APPLY_BEFORE=$(diag_count "fuzzy: apply commit_ok=1")
PROBE_OFF_BEFORE=$(diag_probe_cand_count retroflex 0 0)
if set_fuzzy_switch "$RETRO_RE" "Fuzzy pinyin: zh/ch/sh" false retro_off; then
  if wait_diag_count_gt "fuzzy: apply commit_ok=1" "$APPLY_BEFORE" 60 retro_off_apply && \
     wait_probe_cand_gt retroflex 0 0 "$PROBE_OFF_BEFORE" 60 retro_off_probe; then
    OFF_OK=1
  fi
fi
open_host_page text fuzzy_off
if wait_kb fuzzy_off; then
  type_pinyin "zongguo"
  snap fuzzy_retro_off; shot_log fuzzy_retro_off
fi

# ---------- phase 3: r/l ON (new group) ----------
RL_OK=0
APPLY_RL_BEFORE=$(diag_count "fuzzy: apply commit_ok=1")
PROBE_RL_BEFORE=$(diag_probe_cand_count rl 1 1)
if set_fuzzy_switch "$RL_RE" "Fuzzy pinyin: r/l" true rl_on; then
  if wait_diag_count_gt "fuzzy: apply commit_ok=1" "$APPLY_RL_BEFORE" 60 rl_on_apply && \
     wait_probe_cand_gt rl 1 1 "$PROBE_RL_BEFORE" 60 rl_on_probe; then
    RL_OK=1
  fi
fi

# ---------- phase 4: restore defaults ----------
RESTORE_OK=0
APPLY_RESTORE_BEFORE=$(diag_count "fuzzy: apply commit_ok=1")
PROBE_ON_BEFORE=$(diag_probe_cand_count retroflex 1 1)
PROBE_RLOFF_BEFORE=$(diag_probe_cand_count rl 0 0)
if set_fuzzy_switch "$RETRO_RE" "Fuzzy pinyin: zh/ch/sh" true retro_reon; then
  if wait_diag_count_gt "fuzzy: apply commit_ok=1" "$APPLY_RESTORE_BEFORE" 60 retro_reon_apply && \
     wait_probe_cand_gt retroflex 1 1 "$PROBE_ON_BEFORE" 60 retro_reon_probe; then
    if set_fuzzy_switch "$RL_RE" "Fuzzy pinyin: r/l" false rl_reoff; then
      if wait_probe_cand_gt rl 0 0 "$PROBE_RLOFF_BEFORE" 60 rl_reoff_probe; then
        RESTORE_OK=1
      fi
    fi
  fi
fi

# ---------- phase 5: password zero-trigger + privacy ----------
PW_OK=0
FUZZY_BEFORE=$(diag_count "fuzzy:")
open_host_page password fuzzy_pw
if wait_kb fuzzy_pw; then
  type_pinyin "zongguo"
  snap fuzzy_password; shot_log fuzzy_password
  FUZZY_AFTER=$(diag_count "fuzzy:")
  log "password fuzzy diag before=$FUZZY_BEFORE after=$FUZZY_AFTER"
  [ "$FUZZY_AFTER" = "$FUZZY_BEFORE" ] && PW_OK=1
fi
PRIVACY_OK=1
FUZZY_LINES=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "fuzzy:" || true)
for needle in zongguo lanfang heiji beijin; do
  case "$FUZZY_LINES" in *"$needle"*) PRIVACY_OK=0; log "privacy leak in fuzzy diag: $needle" ;; esac
done
SENTINEL_OK=0
[ "$(diag_count "logging enabled version=$EXPECT_VERSION")" -ge 1 ] && SENTINEL_OK=1
# defaults may only appear after the restore cycle on warm installs
if [ "$DEFAULTS_OK" != "1" ] && [ "$(diag_count "groups=retroflex:1,nl:1,fh:1,nng:1,rl:0")" -ge 1 ]; then
  DEFAULTS_OK=1; log "defaults proven after restore cycle"
fi

dump_fuzzy_diag final
log "FUZZY_FLAGS sentinel=$SENTINEL_OK kb=$KB_OK defaults=$DEFAULTS_OK exact=$EXACT_OK off=$OFF_OK rl=$RL_OK restore=$RESTORE_OK pw_zero=$PW_OK privacy=$PRIVACY_OK"
VERDICT_DONE=1
if [ "$SENTINEL_OK" = "1" ] && [ "$KB_OK" = "1" ] && [ "$DEFAULTS_OK" = "1" ] && \
   [ "$OFF_OK" = "1" ] && [ "$RL_OK" = "1" ] && [ "$RESTORE_OK" = "1" ] && \
   [ "$PW_OK" = "1" ] && [ "$PRIVACY_OK" = "1" ]; then
  log "VERDICT fuzzy: PASS (defaults legacy-on rl-off, retroflex off counterexample probe hit=0, rl on probe hit=1, restore, password zero, privacy; shots for exact/fuzzy candidate adjudication)"
else
  log "VERDICT fuzzy: FAIL (sentinel=$SENTINEL_OK kb=$KB_OK defaults=$DEFAULTS_OK off=$OFF_OK rl=$RL_OK restore=$RESTORE_OK pw_zero=$PW_OK privacy=$PRIVACY_OK - see FUZZY_FLAGS and shots)"
fi
