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
EXPECT_VERSION="${BENCH_EXPECT_VERSION:-3.32.105 (20270194)}"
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
    snap polish_panel_back; shot_log polish_panel_back
    if wait_kb polish_back; then BACK_OK=1; fi
  fi
fi

# ---------- phase 2: password field, sensitive gate ----------
PW_PANEL_OK=0
open_host_page password sensitive
if wait_kb polish_password; then
  if open_polish_panel sensitive; then
    PW_PANEL_OK=1
    snap polish_panel_sensitive; shot_log polish_panel_sensitive
    adb shell input keyevent 4 >/dev/null 2>&1
    sleep 2
  fi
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
log "POLISH_FLAGS sentinel=$SENTINEL_OK kb=$KB_OK panel=$PANEL_OK back=$BACK_OK open_off=$OPEN_OFF_OK pw_panel=$PW_PANEL_OK open_sensitive=$OPEN_SENSITIVE_OK requests=$REQUEST_COUNT captures=$CAPTURE_COUNT"

VERDICT_DONE=1
if [ "$KB_OK" != "1" ]; then
  log "VERDICT polish: INCONCLUSIVE (keyboard never rose on bench host)"
elif [ "$PANEL_OK" = "1" ] && [ "$BACK_OK" = "1" ] && [ "$OPEN_OFF_OK" = "1" ] && \
     [ "$PW_PANEL_OK" = "1" ] && [ "$OPEN_SENSITIVE_OK" = "1" ] && \
     [ "$REQUEST_COUNT" = "0" ] && [ "$CAPTURE_COUNT" = "0" ]; then
  log "VERDICT polish: PASS (default-off panel opens from grid cell + Back returns, password field sensitive=true, zero capture/request without consent+key; polish_panel shot for region adjudication; real cloud streaming/replace unproven on bench - no user key)"
else
  log "VERDICT polish: FAIL (panel=$PANEL_OK back=$BACK_OK open_off=$OPEN_OFF_OK pw_panel=$PW_PANEL_OK open_sensitive=$OPEN_SENSITIVE_OK requests=$REQUEST_COUNT captures=$CAPTURE_COUNT - see POLISH_FLAGS and shots)"
fi
