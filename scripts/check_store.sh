#!/usr/bin/env bash
# spike117 framework + spike124 install + spike125 index.
# STORE_FLAGS: schema1 shrink, schema2 parse, grant default-off
# +toggle, domain/ssrf deny, hostver gate, Ed25519 sig
# ok/tamper, consent diff, diag privacy.
# INSTALL_FLAGS (spike124): synthetic parse/install chain in
# temp ids — parse_no_land, confirm_default_off,
# sig_tamper_reject, downgrade_reject, local_downgrade_confirm,
# diff_reconfirm, atomic_switch, smoke_rollback,
# legacy_migrate, uninstall_retain, tofu_mismatch, privacy,
# restore_off. Diag carries counts only.
# LICENSE_FLAGS (spike139 R3): license_missing_store_reject,
# license_missing_local_warn, license_mismatch + privacy needles
# SelftestMarker/selftestauthor must not leak into diag.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK store (spike117 plugin-store framework) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.146 (20270235)}"
log "expected version: $EXPECT_VERSION"
VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT store: INCONCLUSIVE (script aborted before verdict section; see log above)"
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
  log "STORE_SHOT $1.png bytes=$bytes sha256=$sha"
}

diag_count() {
  local n
  n=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -cF "$1" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}

dump_stats_diag() { # $1 label: status fuzzy: lines for adjudication
  log "STORE_DIAG_DUMP begin ($1)"
  adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -E "store:" | tail -40 | \
    while IFS= read -r line; do log "STORE_DIAG $line"; done
  log "STORE_DIAG_DUMP end ($1)"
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
  dump_stats_diag "$4"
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
  local url="data:text/html,<meta name=viewport content=\"width=device-width\"><h1>SCENE%48OST</h1><input type=$1 placeholder=SCENE%5FINPUT autofocus style=\"display:block;font-size:40px;width:92%;height:250px\">"
  adb shell "am start -a android.intent.action.VIEW -d '$url' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1
  sleep 4
  local i t
  for i in 1 2 3; do
    dump_ui "store_host_$2_$i"
    for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
      if find_tap "$EV/store_host_$2_$i.xml" "$t"; then sleep 2; break; fi
    done
    if $UI find-text "$EV/store_host_$2_$i.xml" "SCENE" >/dev/null 2>&1; then
      log "host page marker seen ($2 pass $i)"; break
    fi
    sleep 2
  done
  tap_xy "$CX" $((SH / 4)); sleep 2
}

# The scene switch sits after the fuzzy group rows on the Virtual
# keyboard subpage; checked state is read from the row's Switch node.
PHRASE_RE='Input statistics|输入统计|輸入統計'

switch_checked() { # $1 dump basename $2 title substring (en)
  # run14: the row sat half-exposed at the screen bottom, its own
  # Switch was absent from the dump, and the ancestor climb read
  # the PREVIOUS row's switch (r/l, default off) - checked=false
  # while the probe proved the pref was on. Read the Switch whose
  # bounds center-y is nearest the title's, and only within one
  # row height; otherwise unknown (caller centers the row first).
  python3 - "$EV/$1.xml" "$2" <<'PY' 2>/dev/null || echo unknown
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception:
    print("unknown"); raise SystemExit
needle = re.compile(sys.argv[2], re.IGNORECASE)
def center_y(n):
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds") or "")
    return (int(m.group(2)) + int(m.group(4))) // 2 if m else None
title_y = None
for n in root.iter():
    if needle.fullmatch((n.get("text") or "").strip()):
        title_y = center_y(n)
        break
if title_y is None:
    print("unknown"); raise SystemExit
best = None
for n in root.iter():
    if (n.get("class") or "").endswith(("Switch", "CheckBox")):
        y = center_y(n)
        if y is None:
            continue
        d = abs(y - title_y)
        if best is None or d < best[0]:
            best = (d, n.get("checked") or "unknown")
print(best[1] if best and best[0] <= 160 else "unknown")
PY
}

row_center_y() { # $1 dump basename $2 title substring -> center y or -1
  python3 - "$EV/$1.xml" "$2" <<'PY' 2>/dev/null || echo -1
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception:
    print(-1); raise SystemExit
rx = re.compile(sys.argv[2], re.IGNORECASE)
for n in root.iter():
    if rx.fullmatch((n.get("text") or "").strip()):
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds") or "")
        print((int(m.group(2)) + int(m.group(4))) // 2 if m else -1)
        raise SystemExit
print(-1)
PY
}

center_row() { # $1 dump basename $2 needle $3 label
  # Scroll just enough to bring the switch row into the middle
  # band [SH/4, 3SH/4] before reading checked or tapping, so the
  # row's own Switch node is composed in the dump (run14 on=0).
  local base="$1" needle="$2" label="$3" c cy delta
  for c in 1 2 3 4 5 6; do
    cy=$(row_center_y "$base" "$needle")
    case "$cy" in ''|*[!0-9-]*) cy=-1 ;; esac
    if [ "$cy" -lt 0 ]; then
      log "scene row center ($label pass $c): title not in dump"
      return 1
    fi
    if [ "$cy" -ge $((SH / 4)) ] && [ "$cy" -le $((SH * 3 / 4)) ]; then
      log "scene row centered ($label pass $c): cy=$cy band=[$((SH / 4)),$((SH * 3 / 4))]"
      return 0
    fi
    delta=$((cy - SH / 2))
    log "scene row center ($label pass $c): cy=$cy delta=$delta - small swipe"
    if [ "$delta" -gt 0 ]; then
      adb shell input swipe "$CX" $((SH * 3 / 4)) "$CX" $((SH * 3 / 4 - delta)) 400 >/dev/null 2>&1
    else
      adb shell input swipe "$CX" $((SH / 4)) "$CX" $((SH / 4 - delta)) 400 >/dev/null 2>&1
    fi
    sleep 1
    dump_ui "$base"
  done
  log "scene row center ($label): still outside band after 6 swipes cy=$(row_center_y "$base" "$needle")"
  return 1
}

FS_CHECKED_AFTER="unknown"
set_switch() { # $1 title regex $2 en substring $3 true/false $4 label
  local re="$1" needle="$2" want="$3" label="$4"
  local i marker dir="up" top_passes=0 prev_hash="" hash checked
  FS_CHECKED_AFTER="unknown"
  adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  local vk_open=0 backs=0
  for i in $(seq 1 40); do
    dump_ui "store_vk_nav_${label}_$i"
    if $UI find-text "$EV/store_vk_nav_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      vk_open=1; log "scene switch row visible ($label nav pass $i)"; break
    fi
    if find_tap "$EV/store_vk_nav_${label}_$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
      vk_open=1; log "virtual keyboard page opened ($label nav pass $i)"; sleep 2; break
    fi
    marker="$(settings_subpage_marker "$EV/store_vk_nav_${label}_$i.xml")"
    if [ -n "$marker" ] && [ "$marker" != "virtual-keyboard" ] && [ "$backs" -lt 4 ]; then
      backs=$((backs + 1))
      log "phrase nav ($label pass $i): subpage marker=$marker - Back to root ($backs/4)"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2; continue
    fi
    hash="$(sha256sum "$EV/store_vk_nav_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
    if [ "$dir" = "up" ] && { [ "$top_passes" -ge 12 ] || { [ "$top_passes" -ge 1 ] && [ -n "$hash" ] && [ "$hash" = "$prev_hash" ]; }; }; then
      dir="down"; log "phrase nav ($label): settings top reached - searching downward"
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
  for i in $(seq 1 30); do
    dump_ui "store_vk_row_${label}_$i"
    if $UI find-text "$EV/store_vk_row_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      if ! center_row "store_vk_row_${label}_$i" "$needle" "$label"; then
        # run18: collection title above viewport, only the Apply
        # row summary ("Let scene categories nudge...") matched
        # the unanchored regex; tapping hit Apply. Never tap on
        # unknown - scroll toward top and keep searching.
        log "scene switch row not centerable ($label pass $i) - not tapping, search upward"
        scroll_settings_toward_top "$CX" "$SH"
        continue
      fi
      if ! $UI find-text "$EV/store_vk_row_${label}_$i.xml" "$re" >/dev/null 2>&1; then
        log "scene switch row lost while centering ($label pass $i) - keep searching"
        continue
      fi
      checked=$(switch_checked "store_vk_row_${label}_$i" "$needle")
      if [ "$checked" = "unknown" ]; then
        log "scene switch checked unknown ($label pass $i) - not tapping, keep searching"
        scroll_settings_toward_top "$CX" "$SH"
        continue
      fi
      log "scene switch row found ($label pass $i) checked=$checked want=$want"
      snap "store_switch_${label}_before"; shot_log "store_switch_${label}_before"
      if [ "$checked" = "$want" ]; then
        FS_CHECKED_AFTER="$checked"
        log "scene switch already $want ($label) - not tapping"
        return 0
      fi
      if find_tap "$EV/store_vk_row_${label}_$i.xml" "$re"; then
        sleep 2
        local r
        for r in 1 2 3; do
          dump_ui "store_switch_${label}_after"
          center_row "store_switch_${label}_after" "$needle" "${label}_after" || true
          FS_CHECKED_AFTER=$(switch_checked "store_switch_${label}_after" "$needle")
          log "scene switch after tap ($label readback $r) checked=$FS_CHECKED_AFTER want=$want"
          [ "$FS_CHECKED_AFTER" = "$want" ] && break
          sleep 1
        done
        snap "store_switch_${label}_after"; shot_log "store_switch_${label}_after"
        return 0
      fi
      log "scene switch row tap failed ($label pass $i)"; return 1
    fi
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  log "scene switch row NOT found on virtual keyboard page ($label)"
  return 1
}


# ---------- helpers ----------
clear_comp() {
  local i
  for i in 1 2 3 4 5 6 7 8 9 10; do adb shell input keyevent KEYCODE_DEL >/dev/null 2>&1; sleep 0.2; done
  sleep 1
}

tap_space() {
  local xy
  xy=$(bench_pt "$SW" "$SH" 500 772)
  tap_xy $xy
  sleep 2
}

diag_total() { # $1 field name -> last value in stats: commit lines
  adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | \
    grep -F "stats: commit" | tail -1 | \
    sed -n "s/.*$1=\([0-9]*\).*/\1/p"
}

# Find a plain row (view/clear/self-test) on the Virtual keyboard
# page by scrolling down, center it, tap it.
tap_settings_row() { # $1 title regex $2 en needle $3 label
  local re="$1" needle="$2" label="$3" i
  adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  # Reuse switch navigation shape: if the row is not visible, open
  # Virtual keyboard first (same search as set_switch, condensed
  # by searching for the row while scrolling both pages).
  for i in $(seq 1 40); do
    dump_ui "store_row_nav_${label}_$i"
    if $UI find-text "$EV/store_row_nav_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      center_row "store_row_nav_${label}_$i" "$needle" "$label" || true
      if find_tap "$EV/store_row_nav_${label}_$i.xml" "$re"; then
        log "settings row tapped ($label pass $i)"
        sleep 2
        snap "store_row_${label}"; shot_log "store_row_${label}"
        return 0
      fi
    fi
    if find_tap "$EV/store_row_nav_${label}_$i.xml" "^Virtual keyboard$|虚拟键盘|虛擬鍵盤"; then
      log "virtual keyboard page opened ($label nav pass $i)"
      sleep 2
      continue
    fi
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  log "settings row NOT found ($label)"
  return 1
}


# ---------- phase 1: keyboard up, no store diag yet ----------
KB_OK=0
STORE_BEFORE=$(diag_count "store:")
open_host_page text store_off
if wait_kb store_off; then KB_OK=1; clear_comp; fi
log "store diag before selftest: $STORE_BEFORE"

# ---------- phase 2: framework self-test row ----------
SCHEMA1_OK=0; SCHEMA2_OK=0; DEFAULT_OFF_OK=0; GRANT_OK=0
DOMAIN_OK=0; SSRF_OK=0; HOSTVER_OK=0; SIG_OK=0; SIG_TAMPER_OK=0; DIFF_OK=0
PARSE_NOLAND_OK=0; CONFIRM_OFF_OK=0; SIG_REJECT_OK=0; DOWNGRADE_OK=0
LOCAL_DOWN_OK=0; DIFF_RECONFIRM_OK=0; ATOMIC_OK=0; SMOKE_RB_OK=0
LEGACY_OK=0; RETAIN_OK=0; TOFU_OK=0; RESTORE_OK=0
IDX_SIG_OK=0; IDX_TAMPER_OK=0; IDX_KID_OK=0; IDX_ROLLBACK_OK=0
IDX_EQUAL_OK=0; IDX_EXPIRED_OK=0; IDX_304_OK=0; IDX_200_OK=0
IDX_SUBFILE_OK=0; IDX_ENTRY_OK=0; IDX_DL_OK=0; IDX_REVOKE_BLOCK_OK=0
IDX_REVOKE_WARN_OK=0; IDX_HOST_OK=0; IDX_OFFLINE_OK=0; IDX_RESTORE_OK=0
# run76: baseline must count the same needle waited on. STORE_BEFORE
# counts every "store:" line (6 after a preceding revoke check), so
# waiting for "store: selftest" count > 6 never fired and STORE_FLAGS
# zeroed although the selftest diag line was all 1. Capture per-needle
# baselines before the tap (install/index likewise, not fixed 0).
SELF_BEFORE=$(diag_count "store: selftest")
INSTALL_BEFORE=$(diag_count "store: install selftest")
INDEX_BEFORE=$(diag_count "store: index selftest")
if tap_settings_row "^Plugin store self-test$|^插件商店自检$|^插件商店自檢$" "Plugin store self-test|插件商店自检|插件商店自檢" selftest; then
  if wait_diag_count_gt "store: selftest" "$SELF_BEFORE" 20 selftest; then
    SELF_LINE=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "store: selftest" | tail -1)
    log "store selftest line: $SELF_LINE"
    case "$SELF_LINE" in *"schema1=1"*) SCHEMA1_OK=1 ;; esac
    case "$SELF_LINE" in *"schema2=1"*) SCHEMA2_OK=1 ;; esac
    case "$SELF_LINE" in *"defaultOff=1"*) DEFAULT_OFF_OK=1 ;; esac
    case "$SELF_LINE" in *"grantToggle=1"*) GRANT_OK=1 ;; esac
    case "$SELF_LINE" in *"domainDeny=1"*) DOMAIN_OK=1 ;; esac
    case "$SELF_LINE" in *"ssrfDeny=1"*) SSRF_OK=1 ;; esac
    case "$SELF_LINE" in *"hostver=1"*) HOSTVER_OK=1 ;; esac
    case "$SELF_LINE" in *"sigOk=1"*) SIG_OK=1 ;; esac
    case "$SELF_LINE" in *"sigTamper=1"*) SIG_TAMPER_OK=1 ;; esac
    case "$SELF_LINE" in *"diff=1"*) DIFF_OK=1 ;; esac
  fi
  # spike124: install self-test line follows the framework one.
  if wait_diag_count_gt "store: install selftest" "$INSTALL_BEFORE" 20 install; then
    INSTALL_LINE=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "store: install selftest" | tail -1)
    log "store install selftest line: $INSTALL_LINE"
    case "$INSTALL_LINE" in *"parseNoLand=1"*) PARSE_NOLAND_OK=1 ;; esac
    case "$INSTALL_LINE" in *"confirmDefaultOff=1"*) CONFIRM_OFF_OK=1 ;; esac
    case "$INSTALL_LINE" in *"sigTamperReject=1"*) SIG_REJECT_OK=1 ;; esac
    case "$INSTALL_LINE" in *"downgradeReject=1"*) DOWNGRADE_OK=1 ;; esac
    case "$INSTALL_LINE" in *"localDowngradeConfirm=1"*) LOCAL_DOWN_OK=1 ;; esac
    case "$INSTALL_LINE" in *"diffReconfirm=1"*) DIFF_RECONFIRM_OK=1 ;; esac
    case "$INSTALL_LINE" in *"atomicSwitch=1"*) ATOMIC_OK=1 ;; esac
    case "$INSTALL_LINE" in *"smokeRollback=1"*) SMOKE_RB_OK=1 ;; esac
    case "$INSTALL_LINE" in *"legacyMigrate=1"*) LEGACY_OK=1 ;; esac
    case "$INSTALL_LINE" in *"uninstallRetain=1"*) RETAIN_OK=1 ;; esac
    case "$INSTALL_LINE" in *"tofuMismatch=1"*) TOFU_OK=1 ;; esac
    case "$INSTALL_LINE" in *"restoreOff=1"*) RESTORE_OK=1 ;; esac
    case "$INSTALL_LINE" in *"licenseMissingStoreReject=1"*) LIC_STORE_OK=1 ;; esac
    case "$INSTALL_LINE" in *"licenseMissingLocalWarn=1"*) LIC_LOCAL_OK=1 ;; esac
  fi
  # spike125: index self-test line follows.
  if wait_diag_count_gt "store: index selftest" "$INDEX_BEFORE" 20 index; then
    INDEX_LINE=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "store: index selftest" | tail -1)
    log "store index selftest line: $INDEX_LINE"
    case "$INDEX_LINE" in *"sigOk=1"*) IDX_SIG_OK=1 ;; esac
    case "$INDEX_LINE" in *"sigTamper=1"*) IDX_TAMPER_OK=1 ;; esac
    case "$INDEX_LINE" in *"kidUnknown=1"*) IDX_KID_OK=1 ;; esac
    case "$INDEX_LINE" in *"seqRollback=1"*) IDX_ROLLBACK_OK=1 ;; esac
    case "$INDEX_LINE" in *"seqEqualOk=1"*) IDX_EQUAL_OK=1 ;; esac
    case "$INDEX_LINE" in *"expired=1"*) IDX_EXPIRED_OK=1 ;; esac
    case "$INDEX_LINE" in *"etag304=1"*) IDX_304_OK=1 ;; esac
    case "$INDEX_LINE" in *"etag200=1"*) IDX_200_OK=1 ;; esac
    case "$INDEX_LINE" in *"subfileSha=1"*) IDX_SUBFILE_OK=1 ;; esac
    case "$INDEX_LINE" in *"entryMismatch=1"*) IDX_ENTRY_OK=1 ;; esac
    case "$INDEX_LINE" in *"downloadSha=1"*) IDX_DL_OK=1 ;; esac
    case "$INDEX_LINE" in *"revokeBlock=1"*) IDX_REVOKE_BLOCK_OK=1 ;; esac
    case "$INDEX_LINE" in *"revokeWarn=1"*) IDX_REVOKE_WARN_OK=1 ;; esac
    case "$INDEX_LINE" in *"hostAllowlist=1"*) IDX_HOST_OK=1 ;; esac
    case "$INDEX_LINE" in *"offlineFallback=1"*) IDX_OFFLINE_OK=1 ;; esac
    case "$INDEX_LINE" in *"restoreOff=1"*) IDX_RESTORE_OK=1 ;; esac
    case "$INDEX_LINE" in *"licenseMismatch=1"*) LIC_MISMATCH_OK=1 ;; esac
    case "$INDEX_LINE" in *"officialKeys=1"*) OFFICIAL_KEYS_OK=1 ;; esac
  fi
fi
snap store_selftest; shot_log store_selftest

PRIVACY_OK=1
STORE_LINES=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -F "store:" || true)
for needle in example.com evil.example nihao https:// dl.5202014 SelftestMarker selftestauthor; do
  case "$STORE_LINES" in *"$needle"*) PRIVACY_OK=0; log "privacy leak in store diag: $needle" ;; esac
done
SENTINEL_OK=0
[ "$(diag_count "logging enabled version=$EXPECT_VERSION")" -ge 1 ] && SENTINEL_OK=1

dump_stats_diag final
log "INSTALL_FLAGS parse_no_land=$PARSE_NOLAND_OK confirm_default_off=$CONFIRM_OFF_OK sig_tamper_reject=$SIG_REJECT_OK downgrade_reject=$DOWNGRADE_OK local_downgrade_confirm=$LOCAL_DOWN_OK diff_reconfirm=$DIFF_RECONFIRM_OK atomic_switch=$ATOMIC_OK smoke_rollback=$SMOKE_RB_OK legacy_migrate=$LEGACY_OK uninstall_retain=$RETAIN_OK tofu_mismatch=$TOFU_OK privacy=$PRIVACY_OK restore_off=$RESTORE_OK"
log "INDEX_FLAGS index_sig_ok=$IDX_SIG_OK index_sig_tamper=$IDX_TAMPER_OK index_kid_unknown=$IDX_KID_OK seq_rollback=$IDX_ROLLBACK_OK seq_equal_ok=$IDX_EQUAL_OK index_expired=$IDX_EXPIRED_OK etag_304=$IDX_304_OK etag_200=$IDX_200_OK subfile_sha_mismatch=$IDX_SUBFILE_OK entry_manifest_mismatch=$IDX_ENTRY_OK download_sha_mismatch=$IDX_DL_OK revoke_block=$IDX_REVOKE_BLOCK_OK revoke_warn=$IDX_REVOKE_WARN_OK host_allowlist=$IDX_HOST_OK offline_fallback=$IDX_OFFLINE_OK official_keys=${OFFICIAL_KEYS_OK:-0} privacy=$PRIVACY_OK restore_off=$IDX_RESTORE_OK"
log "LICENSE_FLAGS license_missing_store_reject=${LIC_STORE_OK:-0} license_missing_local_warn=${LIC_LOCAL_OK:-0} license_mismatch=${LIC_MISMATCH_OK:-0} privacy=$PRIVACY_OK"
log "STORE_FLAGS sentinel=$SENTINEL_OK kb=$KB_OK schema1_old_pkg=$SCHEMA1_OK schema2_parse=$SCHEMA2_OK default_off=$DEFAULT_OFF_OK grant_toggle=$GRANT_OK domain_deny=$DOMAIN_OK ssrf_deny=$SSRF_OK hostver_gate=$HOSTVER_OK sig_ok=$SIG_OK sig_tamper=$SIG_TAMPER_OK diff_nonempty=$DIFF_OK privacy=$PRIVACY_OK"
VERDICT_DONE=1
if [ "$SENTINEL_OK" = "1" ] && [ "$KB_OK" = "1" ] && [ "$SCHEMA1_OK" = "1" ] && \
   [ "$SCHEMA2_OK" = "1" ] && [ "$DEFAULT_OFF_OK" = "1" ] && [ "$GRANT_OK" = "1" ] && \
   [ "$DOMAIN_OK" = "1" ] && [ "$SSRF_OK" = "1" ] && [ "$HOSTVER_OK" = "1" ] && \
   [ "$SIG_OK" = "1" ] && [ "$SIG_TAMPER_OK" = "1" ] && [ "$DIFF_OK" = "1" ] && \
   [ "$PRIVACY_OK" = "1" ] && [ "$PARSE_NOLAND_OK" = "1" ] && \
   [ "$CONFIRM_OFF_OK" = "1" ] && [ "$SIG_REJECT_OK" = "1" ] && \
   [ "$DOWNGRADE_OK" = "1" ] && [ "$LOCAL_DOWN_OK" = "1" ] && \
   [ "$DIFF_RECONFIRM_OK" = "1" ] && [ "$ATOMIC_OK" = "1" ] && \
   [ "$SMOKE_RB_OK" = "1" ] && [ "$LEGACY_OK" = "1" ] && \
   [ "$RETAIN_OK" = "1" ] && [ "$TOFU_OK" = "1" ] && \
   [ "$RESTORE_OK" = "1" ] && [ "$IDX_SIG_OK" = "1" ] && \
   [ "$IDX_TAMPER_OK" = "1" ] && [ "$IDX_KID_OK" = "1" ] && \
   [ "$IDX_ROLLBACK_OK" = "1" ] && [ "$IDX_EQUAL_OK" = "1" ] && \
   [ "$IDX_EXPIRED_OK" = "1" ] && [ "$IDX_304_OK" = "1" ] && \
   [ "$IDX_200_OK" = "1" ] && [ "$IDX_SUBFILE_OK" = "1" ] && \
   [ "$IDX_ENTRY_OK" = "1" ] && [ "$IDX_DL_OK" = "1" ] && \
   [ "$IDX_REVOKE_BLOCK_OK" = "1" ] && [ "$IDX_REVOKE_WARN_OK" = "1" ] && \
   [ "$IDX_HOST_OK" = "1" ] && [ "$IDX_OFFLINE_OK" = "1" ] && \
   [ "$IDX_RESTORE_OK" = "1" ] && [ "${LIC_STORE_OK:-0}" = "1" ] && \
   [ "${LIC_LOCAL_OK:-0}" = "1" ] && [ "${LIC_MISMATCH_OK:-0}" = "1" ] && \
   [ "${OFFICIAL_KEYS_OK:-0}" = "1" ]; then
  log "VERDICT store: PASS (framework + install + index v1, diag privacy)"
else
  log "VERDICT store: FAIL (see STORE_FLAGS and shots)"
fi
