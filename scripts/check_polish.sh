#!/usr/bin/env bash
# spike105: AI polish/write v1 scriptable surface.
# The bench has no user API key, so a real cloud call is NOT a
# criterion here (never fabricate one): this check proves the
# gates that must hold before any text can leave the device -
#   (1) switch defaults OFF: grid cell opens the panel, diag
#       "polish: open enabled=false hasKey=false sensitive=false",
#       panel shot for region adjudication, Back returns;
#   (2) password field: panel opens with sensitive=true in diag
#       and zero capture / zero request lines across the whole
#       run (nothing read, nothing sent);
#   (3) sentinel version line.
# Real streaming/replace/undo with a user key is a real-device
# (Vivo) criterion, recorded as unproven by this script.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

log ""
log "=== CHECK polish (spike105 AI polish gates, no-key bench) ==="
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.134 (20270223)}"
log "expected version: $EXPECT_VERSION"
VERDICT_DONE=0
_bench_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT polish: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _bench_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400 ;; esac
CX=$((SW / 2))
STATUS_FILE="/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"

shot_log() { # $1 = basename
  local bytes sha
  bytes=$(wc -c <"$EV/$1.png" 2>/dev/null || echo 0)
  sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "POLISH_SHOT $1.png bytes=$bytes sha256=$sha"
}

diag_count() { # $1 = fixed string
  local n
  n=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -cF "$1" || true)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}

wait_kb() { # $1 = label
  local i fr h
  for i in $(seq 1 15); do
    fr=$(ime_frame_now)
    h=$(frame_height "$fr")
    if [ "${h:-0}" -ge 600 ] 2>/dev/null; then
      log "keyboard ready ($1): frame=[$fr] h=$h"
      return 0
    fi
    sleep 2
  done
  log "keyboard NOT ready ($1): frame=[${fr:-none}]"
  return 1
}

tap_pm() { # $1=x per-mille $2=y per-mille $3=label
  local xy
  xy=$(bench_pt "$SW" "$SH" "$1" "$2")
  if is_xy "$xy"; then tap_xy $xy; return 0; fi
  log "tap $3 NOT located"
  return 1
}


kb_visible() { # $1 = shot basename already snapped; identity + image
  assert_default_ime "polish_kb:$1" >/dev/null 2>&1 || return 1
  kb_locate_shot "$1" "$SH"
}

# spike105台修(run4): 密码获焦证明仿 check_translate run98——
# 哨兵输入后 focused EditText 在 omnibox 带下方且哨兵不在 dump
# 任何节点文本(掩码)才算获焦成立; frame h=1751 是面板窗口
# 残高误判键盘就绪, 不再单凭 frame 高度判键盘。
pw_probe_focus() { # $1=sentinel $2=dump $3=editnodes
  local ln cy
  adb shell input text "$1" >/dev/null 2>&1
  sleep 2
  dump_ui "$2"
  $UI edit-nodes "$EV/$2.xml" >"$EV/$3.txt" 2>/dev/null || true
  while IFS= read -r ln; do [ -n "$ln" ] && log "  pw-focus $ln"; done <"$EV/$3.txt"
  PW_FOCUS_OK=0
  while IFS= read -r ln; do
    case "$ln" in *"centre="*"focused=true"*)
      cy=$(printf '%s' "$ln" | sed -n 's/.*centre=[0-9]*,\([0-9]*\).*/\1/p')
      case "$cy" in ''|*[!0-9]*) cy=0 ;; esac
      if [ "$cy" -gt $((SH * 12 / 100)) ]; then PW_FOCUS_OK=1; fi ;;
    esac
  done <"$EV/$3.txt"
  if $UI find-text "$EV/$2.xml" "$1" >/dev/null 2>&1; then
    PW_FOCUS_OK=0
    log "pw-focus: sentinel $1 visible in dump (omnibox, not password field)"
  fi
}

# Back 后键盘恢复证明: frame 高度回落到面板前量级(非残高
# 1751)且截图 kb_visible 蓝键在场。run4 Back 藏键盘+残高,
# wait_kb 只看 h>=600 误判恢复。
kb_recovered() { # $1=label $2=shot
  local fr h
  fr=$(ime_frame_now); h=$(frame_height "$fr")
  snap "$2"; shot_log "$2"
  if [ "${h:-0}" -ge 600 ] && [ "${h:-0}" -le 1200 ] 2>/dev/null && kb_visible "$2"; then
    log "keyboard recovered ($1): frame=[$fr] h=$h kb_visible=1"
    return 0
  fi
  log "keyboard NOT recovered ($1): frame=[$fr] h=${h:-none} (residual split height or keyboard hidden)"
  return 1
}

# Open the expand grid, tap the polish cell (3rd cell of the
# first group row: handwriting / OCR / AI polish; centres
# measured run #48 pattern x=147/381/615, y=362, retry y=313).
open_polish_panel() { # $1 = label
  local before try
  before=$(diag_count "polish: open")
  for try in 1 2; do
    tap_toolbar_pm "$SW" "$SH" 83 "toolbar grid polish $1 try$try" polish_toolbar_probe
    sleep 3
    snap "polish_grid_$1"
    if [ "$try" = "1" ]; then
      tap_pm 615 362 "grid AI polish cell ($1)"
    else
      tap_pm 611 313 "grid AI polish cell retry ($1)"
    fi
    sleep 3
    if [ "$(diag_count "polish: open")" -gt "$before" ]; then
      log "polish panel opened ($1 try$try): diag polish: open delta proven"
      return 0
    fi
    log "polish panel open unproven ($1 try$try): no new polish: open diag"
    adb shell input keyevent 4 >/dev/null 2>&1
    sleep 2
  done
  return 1
}

open_host_page() { # $1 = input type $2 = label
  local url="data:text/html,<meta name=viewport content=\"width=device-width\"><h1>POLISH%48OST</h1><input type=$1 placeholder=POLISH%5FINPUT autofocus style=\"display:block;font-size:40px;width:92%;height:250px\">"
  adb shell "am start -a android.intent.action.VIEW -d '$url' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1
  sleep 4
  local i
  for i in 1 2 3; do
    dump_ui "polish_host_$2_$i"
    local t
    for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
      if find_tap "$EV/polish_host_$2_$i.xml" "$t"; then sleep 2; break; fi
    done
    if $UI find-text "$EV/polish_host_$2_$i.xml" "POLISH" >/dev/null 2>&1; then
      log "host page marker seen ($2 pass $i)"
      break
    fi
    sleep 2
  done
  tap_xy "$CX" $((SH / 4))
  sleep 2
}

# ---------- phase 1: normal text field, switch default off ----------
OPEN_BEFORE=$(diag_count "polish: open")
open_host_page text normal
KB_OK=0
wait_kb polish_normal && KB_OK=1
snap polish_keyboard_idle; shot_log polish_keyboard_idle

PANEL_OK=0; BACK_OK=0
if [ "$KB_OK" = "1" ]; then
  if open_polish_panel normal; then
    PANEL_OK=1
    snap polish_panel; shot_log polish_panel
    # Back must return from the panel (spike68 unified return).
    adb shell input keyevent 4 >/dev/null 2>&1
    sleep 2
    if kb_recovered polish_back polish_panel_back; then BACK_OK=1; fi
  fi
fi

# ---------- phase 2: password field, sensitive gate ----------
# run4 台侧失败: Back 藏键盘后密码页键盘不在场, frame 残高
# 1751 误判就绪。先点输入框唤回键盘, 再掩码获焦证明, 证明
# 成立才开面板断言 sensitive=true; 未证=PASSWORD_UNCOVERED
# 不判产品。open_host_page 的 placeholder 同为 POLISH_INPUT,
# 哨兵掩码证明与 translate 同口径。
PW_PANEL_OK=0; PW_FOCUS_OK=0
open_host_page password sensitive
tap_xy "$CX" $((SH / 4)); sleep 2
if wait_kb polish_password; then
  pw_probe_focus pwprobe7 polish_pw_focus polish_pw_editnodes
  if [ "$PW_FOCUS_OK" != "1" ]; then
    dump_ui polish_pw_retry_page
    if $UI find-text "$EV/polish_pw_retry_page.xml" "POLISH" >/dev/null 2>&1; then
      log "password focus unproven, marker page present: geometry re-tap + fresh sentinel"
      tap_xy "$CX" $((SH / 4)); sleep 2
      if wait_kb polish_password_retry; then
        pw_probe_focus pwprobe8 polish_pw_focus_retry polish_pw_editnodes_retry
      fi
    else
      log "password focus unproven and marker page gone, no re-probe"
    fi
  fi
  snap polish_pw_focus_shot; shot_log polish_pw_focus_shot
  if [ "$PW_FOCUS_OK" = "1" ]; then
    log "password focus proven: focused EditText below omnibox, sentinel masked"
    if open_polish_panel sensitive; then
      PW_PANEL_OK=1
      snap polish_panel_sensitive; shot_log polish_panel_sensitive
      adb shell input keyevent 4 >/dev/null 2>&1
      sleep 2
      kb_recovered polish_pw_back polish_pw_back || true
    fi
  else
    log "PASSWORD_UNCOVERED: password focus not proven; sensitive gate not judged"
  fi
else
  log "PASSWORD_UNCOVERED: keyboard did not rise on password host"
fi

# ---------- diag adjudication ----------
DIAG_LINES=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -E "polish:|logging enabled" | tail -30 || true)
log "diag polish lines:"
printf '%s\n' "$DIAG_LINES" | while IFS= read -r ln; do [ -n "$ln" ] && log "  $ln"; done

SENTINEL_OK=0
printf '%s' "$DIAG_LINES" | grep -q "logging enabled version=$EXPECT_VERSION" && SENTINEL_OK=1
OPEN_OFF_OK=0
printf '%s' "$DIAG_LINES" | grep -q "polish: open enabled=false" && OPEN_OFF_OK=1
OPEN_SENSITIVE_OK=0
printf '%s' "$DIAG_LINES" | grep -q "polish: open .*sensitive=true" && OPEN_SENSITIVE_OK=1
REQUEST_COUNT=$(diag_count "polish: request")
CAPTURE_COUNT=$(diag_count "polish: capture")
log "POLISH_FLAGS sentinel=$SENTINEL_OK kb=$KB_OK panel=$PANEL_OK back=$BACK_OK open_off=$OPEN_OFF_OK pw_focus=$PW_FOCUS_OK pw_panel=$PW_PANEL_OK open_sensitive=$OPEN_SENSITIVE_OK requests=$REQUEST_COUNT captures=$CAPTURE_COUNT"

VERDICT_DONE=1
if [ "$KB_OK" != "1" ]; then
  log "VERDICT polish: INCONCLUSIVE (keyboard never rose on bench host)"
elif [ "$PANEL_OK" = "1" ] && [ "$BACK_OK" = "1" ] && [ "$OPEN_OFF_OK" = "1" ] && \
     [ "$PW_FOCUS_OK" = "1" ] && [ "$PW_PANEL_OK" = "1" ] && [ "$OPEN_SENSITIVE_OK" = "1" ] && \
     [ "$REQUEST_COUNT" = "0" ] && [ "$CAPTURE_COUNT" = "0" ]; then
  log "VERDICT polish: PASS (default-off panel opens from grid cell + Back returns, password field sensitive=true, zero capture/request without consent+key; polish_panel shot for region adjudication; real cloud streaming/replace unproven on bench - no user key)"
else
  log "VERDICT polish: FAIL (panel=$PANEL_OK back=$BACK_OK open_off=$OPEN_OFF_OK pw_focus=$PW_FOCUS_OK pw_panel=$PW_PANEL_OK open_sensitive=$OPEN_SENSITIVE_OK requests=$REQUEST_COUNT captures=$CAPTURE_COUNT - see POLISH_FLAGS and shots)"
fi
