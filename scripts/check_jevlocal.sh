#!/usr/bin/env bash
# spike149 item 9: check_jevlocal expanded criteria (local
# strategist panel/settings/self-test). Prepared locally with
# the spike149 tree; push ONLY together with the spike149
# package in the push round -- on a 3.32.148 package the new
# rows/route lines do not exist and this script is EXPECTED
# to FAIL/INCONCLUSIVE. Do not push ahead of the package.
# EXPECT_VERSION sentinel flipped to 3.32.149 (20270238) in
# the spike149 push round (whole-script action, with the
# spike149 package -- not ahead of it). spike150 criteria
# below are prepared locally with the spike150 tree: push
# ONLY with the spike150 package; sentinel flipped to
# 3.32.150 (20270239) in that push round; on a 3.32.149 package
# the download-start anchors do not exist and this script
# is EXPECTED to FAIL/INCONCLUSIVE. spike151 criteria below
# (infer diag anchors + KV prefix-cache second request) are
# prepared with the spike151 tree: push ONLY with the
# spike151 package; sentinel flipped to 3.32.151 (20270240)
# in that push round; on a 3.32.150 package the infer diag
# suffix does not exist and full mode is EXPECTED to
# FAIL/INCONCLUSIVE (run #95 shape: first token over the
# product 30s tier, no rate anchors to attribute it).
# spike152 criteria below (D+E, user picked 2026-12-31):
# diag three-run cache probe (cold/hot/forked negative
# control, greedy hash equal) as full_diag_cache PASS
# gate; real-fixture second request demoted to record-only
# full_cache_record with explicit cache_verified=false
# when the first generation is unproven. Prepared locally
# with the spike152 tree: push ONLY with the spike152
# package, sentinel flip to 3.32.152 (20270241) in that
# push round; on a 3.32.151 package the diag row does not
# exist and full mode is EXPECTED INCONCLUSIVE.
#
# Criteria (anchors verified against product source):
#  1. Default state: local-reply switch (keyboard_jev_local_
#     reply, AppPrefs.kt) and cloud-fallback switch
#     (keyboard_jev_cloud_fallback) both read checked=false
#     before any tap; panel route diag
#     "strategist route=CLOUD_DEFAULT state=- swap=0"
#     (JevPlugin.kt startDraftRun) and group headers carry NO
#     source label (StrategistPanelLogic persona/strategist
#     Meta null on CLOUD_DEFAULT) -- header wording is judged
#     by the adjudicator on jevlocal_panel_default.png, the
#     IME window has no uiautomator nodes.
#  2. Local on + model not downloaded (the only reachable
#     bench state while MODEL_URL is empty): route diag
#     "strategist route=DEGRADED state=NOT_DOWNLOADED swap=0",
#     strategist group arrives items=0 ("draft group=
#     strategist arrived ... items=0", onExternalGroup), no
#     "strategist local done/failed" line, and the panel shot
#     jevlocal_panel_degraded.png must show verbatim the
#     MODEL_MISSING degraded note (StrategistDegradedCopy in
#     StrategistContextMapper.kt; expected text is logged as
#     JEVLOCAL_EXPECT_DEGRADED) under the local-source header
#     label (StrategistPanelLogic.STRATEGIST_LOCAL_LABEL),
#     with NO candidate rows in that group. Zero silent cloud:
#     there is NO per-group cloud-request counter in diag
#     (draftAndRank includeStrategist=false is code-only), so
#     this is anchored by route=DEGRADED + items=0 + note/
#     label on the shot; the counter gap is stated, not faked.
#     Run #92 tap race: the first toolbar tap DID open the
#     degraded panel (route=DEGRADED + strategist items=0 +
#     persona items=2 in diag), but lib tap_toolbar_pm shot
#     immediately, still saw the keyboard, judged
#     NO_TRANSITION, then its attempt-2 measures all read
#     the open panel (blue_n=3551 blue_top=1584) as invalid
#     and it skipped the second tap; run_panel returned
#     not-reached without waiting for diag or snapping the
#     panel. run_panel now treats an unverified tap as
#     "maybe open": it waits (90s) for a NEW route diag line
#     since the pre-tap baseline, snaps the panel twice
#     (route+8s, +14s), and only then accepts the round if
#     a panel shot corroborates (panel_shot_corroborates:
#     shot has content and the keyboard blue key is gone or
#     shifted >200px vs pre-tap). No new route line, or a
#     shot still showing the plain keyboard, stays
#     INCONCLUSIVE not-reached -- never a fake PASS, and
#     the route/items0 criteria above are unchanged. The
#     degraded items=0 flag additionally requires a NEW
#     strategist arrival since phase 6 baseline, so a stale
#     arrival line can neither pass nor fail the round.
#  3. Settings rows jev_local_model_status/_download/_delete
#     (KeyboardSettingsFragment.kt): status summary states
#     not-downloaded + about 986 MB (MODEL_BYTES=986054848,
#     strings jev_local_model_not_downloaded/_size_mb).
#     spike150: tapping download starts the real 11-shard
#     fetch -- the bench must NOT pull the full 986 MB, so
#     the anchor is start+first-shard+cancel, not completion:
#     diag "jevlocal: download start shards=11", then
#     "jevlocal: shard start index=0", the download row
#     retitles to Cancel (jev_local_model_cancel), tapping
#     it yields "jevlocal: download cancel requested" and
#     "jevlocal: download done ... reason=cancelled" with
#     partial shards kept. Run #94: the bench network read
#     as metered (isMetered unknown=metered), so tapping
#     download logged "download refused reason=metered" and
#     raised the product confirm dialog ("Metered network:
#     the ~986 MB model will not download without
#     confirmation", KeyboardSettingsFragment
#     attemptModelDownload; OK re-attempts with
#     allowMetered=true) -- the script then dismissed it as
#     INCONCLUSIVE and never started the fetch. The wait
#     now polls both paths: a direct download start (runs
#     #92/#93, non-metered) continues untouched, a metered
#     dialog is confirmed with OK (the real product flow)
#     and the wait resumes for download start. A storage
#     refusal, a refusal after confirmation, or a network
#     failure on bench egress stays INCONCLUSIVE (gate
#     proven, fetch not), never a fake PASS; a no_url
#     refusal is a FAIL (downloader regression). Run #98:
#     the fetch outran the cancel tap (shard index=10 at
#     tap time, done READY full bytes, no cancel diag) --
#     download_cancel_class records that as INCONCLUSIVE
#     download-cancel-raced-ready with the flag still 0
#     (READY/delete evidence never substitutes for cancel
#     proof; only reason=cancelled passes), and the cancel
#     tap now takes a fast path from one fresh dump so the
#     cancellable window is reached earlier. A cancel
#     tapped at shard index<=8 ending READY is NOT excused
#     as a race. Afterwards
#     delete confirm OK removes the partial (diag deleted=1)
#     so later phases see NOT_DOWNLOADED again; when no
#     download started, delete opens the confirm dialog
#     (jev_local_model_confirm_delete) and Cancel closes it
#     with no delete diag. Money-stance Switch (descriptor
#     key strategist_money_willing, JevPlugin.kt/JevConfig.kt,
#     default false) visible unchecked. Actual render site
#     (source-verified spike149 bench-fix round): there is NO
#     separate JEV plugin settings page -- PluginRegistry.
#     populateSettings renders every descriptor inline on the
#     settings HOME list (MainFragment smart zone, plugin
#     category after Advanced/Script plugins/Plugin store);
#     JEV is the first factory, so its rows run enable switch,
#     three SecretText API-key rows, kb-learning switch,
#     dossier switch, money switch, sms switch, each with
#     summary "JEV". Run #90 never reached it: phase 5 relied
#     on lib settings_subpage_marker to Back out of the
#     Virtual keyboard subpage, but is_settings_home
#     false-positives there (VK summaries contain the words
#     "user dictionary", ui.py find-text is case-insensitive
#     substring), the marker stayed empty, and all 25 search
#     scrolls ran on the VK subpage. Phase 5 now classifies
#     the page directly (money_page_kind, check_glide run40
#     precedent), Backs only on a proven VK subpage, and
#     searches the home list toward-top first then downward
#     with stall detection. Criteria unchanged: found +
#     checked=false passes, checked=true FAILs, not found /
#     state unknown stays INCONCLUSIVE.
#  4. Self-test row jev_local_selftest: diag "jevlocal:
#     selftest" all ten flags =1 under current semantics
#     (JevLocalSelfTest in ReplyEngine.kt: dlGate=1 means
#     the pinned 11-shard manifest sums to the model, wifi
#     may download and metered needs confirmation;
#     modelMissing=1 means model not ready on this bench).
#  5. Privacy: jevlocal:/strategist diag lines carry counts/
#     timings only -- fixture marker words and the synthetic
#     self-test tokens must not appear in them.
#  6. Shots: jevlocal_settings_model.png (three rows),
#     jevlocal_settings_downloading.png, jevlocal_delete_dialog
#     .png, jevlocal_money_switch.png, jevlocal_panel_
#     default.png, jevlocal_panel_degraded.png. The visual
#     15-shot gate is NOT duplicated here.
#  7. FULL mode only (check name jevlocalfull, wrapper sets
#     JEVLOCAL_FULL=1; default jevlocal never pulls the full
#     986 MB): after the default phases (which cancel+delete
#     the partial, so the full fetch starts resume=0), tap
#     download again and wait for completion -- diag
#     "jevlocal: download start shards=11 bytes=986054848",
#     shard starts for all 11 indices (fresh fetch), then
#     "jevlocal: model verifying bytes=986054848" (whole-file
#     sha256 in assembleAndInstall), "jevlocal: model
#     installed=1 bytes=986054848", "jevlocal: download done
#     state=READY reason=ok bytes=986054848"
#     (JevLocalModelManager). Settings status then reads
#     Ready + 986 MB. Then local switch on and the fixture
#     panel must route "strategist route=LOCAL state=READY"
#     (JevPlugin startDraftRun; STATE_READY="READY") and
#     finish "strategist local done gen= items=N fallback=0
#     filtered= loadMs= inferMs=" with N>=1 plus a NEW
#     "draft group=strategist arrived ... items=N" N>=1 --
#     fallback=1 is the explicit safe-fallback line (not a
#     model candidate, StrategistPanelLogic.localGroup) and
#     stays INCONCLUSIVE, never a fake PASS. Shots:
#     jevlocalfull_downloading.png, jevlocalfull_settings_
#     ready.png, jevlocal_panel_local.png (+settled).
#     The phase-7 download tap uses the same metered-dialog
#     confirm wait as phase 3 (run #94 blocked both taps).
#     Budgets: download wait 660s (run #92/#93 measured
#     ~94 MB/9.5s, full fetch ~100s order + assembly/sha),
#     local done wait 240s (product tiers: load 45s,
#     generate 90s, StrategistTimeouts); run_checks gives
#     jevlocalfull 1800s. Network/storage failure on bench
#     egress = INCONCLUSIVE; no_url refusal or checksum/
#     sha_mismatch = FAIL; local failed reason native/
#     not_wired/model_missing after READY = FAIL, timeout/
#     oom/process_died/metered/cancelled = INCONCLUSIVE
#     (x86 emulator load/infer speed unproven). The model
#     is left READY (not deleted) at the end.
#     spike151 diag anchors (source-verified verbatim):
#     process diag "jevlocal: strategist stage=done gen=
#     epoch= outLen= loadMs= inferMs=" + StrategistPerf.
#     formatInferStats suffix "prefillMs= prefillTokS=
#     ttftMs= decodeTokS= prefixCachedTokens=
#     prefillTokensActual= threadsUsed=batch/decode"
#     (ttftMs=-1 = no first token sampled); stage=failed
#     carries the same suffix only when the engine outcome
#     exists (early fail paths log stats=null, no suffix);
#     warmup line "jevlocal: strategist stage=warmup epoch=
#     ok= loadMs= reason= warmupPrefillMs= warmupReason="
#     (dummy prefill timed apart, dummy failure never flips
#     warmup ok). Product FIRST_TOKEN tier stays 30s; the
#     bench functional tier is the rate anchor: prefillTokS
#     >=10 on a >=100-token actual prefill (dual-AI consult
#     2026-12-30; smaller suffixes are rate-noisy and only
#     logged). First token still over 30s with anchors
#     present = INCONCLUSIVE attributed by prefillTokS/
#     threadsUsed (bench-slow vs product), never a fake
#     PASS and never a FAIL for emulator speed alone.
#     Missing anchors: stage=done without the suffix is a
#     FAIL (the sentinel proves the 3.32.151 package and
#     source always appends the suffix on done, so absence
#     is a diag regression, not an old package); stage=
#     failed without the suffix stays INCONCLUSIVE (early
#     fail paths legitimately have no stats); no new
#     warmup line stays INCONCLUSIVE (warmup not reached),
#     a warmup ok=1 line without warmupPrefillMs is FAIL.
#     KV prefix cache: after a first LOCAL done, a second
#     same-fixture request is triggered by closing the
#     panel (BACK) and re-tapping the AI toolbar WITHOUT
#     force-stop (run_panel/open_fixture force-stops the
#     package, which would kill the :strategist process
#     and legitimately cold-clear the KV cache; the swap
#     button has no bench tap precedent and the IME window
#     has no uiautomator nodes). Second stage=done must
#     show prefixCachedTokens>0 and prefillTokensActual
#     below the first request's; cached=0 with loadMs=0
#     (no reload) is a FAIL (cache not hitting on a near-
#     identical prompt), cached=0 after a reload (loadMs>0,
#     idle release is 120s) or any second-trigger failure
#     is INCONCLUSIVE, never a whole-segment fake FAIL.
#     spike153 first-request prefill cost (local only until
#     the push round flips the sentinel to 3.32.153): the
#     mapper caps relation at 16 chars and background at
#     120 chars (training-distribution alignment), and the
#     fixed SYS prefix (175 tokens measured) is pre-filled
#     at warmup / before onLoaded and kept in KV. Anchors:
#     warmup line gains warmupPrefixTokens= (ok=1 line must
#     carry >=170), stage=prefix line carries
#     warmupPrefixTokens=/warmupPrefixMs=/prefixSkipped=,
#     stage=infer-start carries realTokens=. First real
#     request judged by first_request_class: prefixCached
#     Tokens>=170, realTokens<=340, prefillTokensActual
#     <=170, warmupPrefixTokens>=170 (full_prefix flag in
#     the PASS gate; full_local_gen items>=1 unchanged).
#     Values present but violating = FAIL (slimming/prefix
#     anchor contradicted); unparsed/negative = INCONCLUSIVE.
#     Output equivalence (same input, greedy, cache on/off
#     byte-identical) is NOT closed on this bench: panel
#     candidate text is not in diag and the IME window has
#     no nodes, so only prefixCachedTokens>0 + shrunken
#     actual prefill are judged; the settled panel shot is
#     for the adjudicator's eyeball only. Do not claim
#     true equivalence from this check.
# NOT covered: resume-after-kill, swap temperature
# batches, arm64 device load/infer timing (bench is the
# x86_64 twin; LOCAL timing here does not prove Vivo).
# Privacy-page markers live in check_debt (item 8); not
# repeated here.
# ASCII-only: Chinese anchors are \u escapes (check_debt
# precedent) so a web-UI push cannot mangle them.
# Verdict: PASS = every flag 1 (adjudicator still eyeballs
# the panel/settings shots); FAIL = a product anchor was
# contradicted; INCONCLUSIVE = bench navigation / fixture /
# cloud judge never reached the anchor (no fake PASS).
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib.sh
source "$ROOT/scripts/lib.sh"

# ---- verbatim anchors (decoded for the adjudicator log) ----
ANCHOR_DEGRADED=$'\u672c\u5730\u519b\u5e08\u6a21\u578b\u5c1a\u672a\u4e0b\u8f7d\uff0c\u8fd9\u7ec4\u6ca1\u6709\u751f\u6210\u3002\u4e0b\u8f7d\u540e\u53ef\u5728\u672c\u673a\u751f\u6210\uff1b\u6ca1\u6709\u8054\u7f51\u751f\u6210\u3002'
ANCHOR_LABEL_PERSONA_CLOUD=$'\u5c0f\u7a7a\u7248 \u00b7 \u4e91\u7aef\u751f\u6210'
ANCHOR_LABEL_STRATEGIST_LOCAL=$'\u72d7\u5934\u519b\u5e08\u7248 \u00b7 \u672c\u673a\u751f\u6210'
ANCHOR_LABEL_STRATEGIST_CLOUD=$'\u72d7\u5934\u519b\u5e08\u7248 \u00b7 \u4e91\u7aef\u751f\u6210'
CANARY_FIXTURE_1=$'\u660e\u5929\u8bb0\u5f97\u5e26\u7968'
CANARY_FIXTURE_2=$'\u606d\u559c\u53d1\u8d22'

# ---- pure criteria helpers (offline-testable) ----
selftest_flags_ok() { # $1 = selftest diag line -> 1/0
  local f
  for f in noSilentCloud localFirst cloudOptIn routeNone \
      moneyNever moneyStance moneyNormal dlGate shaRefuse \
      modelMissing; do
    case "$1" in *"$f=1"*) ;; *) echo 0; return ;; esac
  done
  echo 1
}
route_line_ok() { # $1 = diag line $2 = route -> 1/0
  case "$1" in
    *"strategist route=$2 state="*" swap="*) echo 1 ;;
    *) echo 0 ;;
  esac
}
degraded_line_ok() { # $1 = diag line -> 1/0 (current state)
  case "$1" in
    *"strategist route=DEGRADED state=NOT_DOWNLOADED swap="*) echo 1 ;;
    *) echo 0 ;;
  esac
}
panel_shot_corroborates() {
  # $1 pre-tap blue_top $2 panel-shot blue_top $3 kb_locate rc
  # (0 = keyboard blue key located as keyboard) $4 blue_n
  # $5 dark_n -> 1/0. Run #92 recovery corroboration: the
  # panel shot must have real content (blue cluster or dark
  # texture; a blank/black shot corroborates nothing) AND
  # must not still show the plain keyboard (blue key gone,
  # or its top shifted >200px from pre-tap, the same shift
  # lib tap_toolbar_pm accepts as a panel transition).
  local pre="$1" post="$2" rc="$3" blue="$4" dark="$5" d
  case "$blue" in ''|*[!0-9]*) blue=0 ;; esac
  case "$dark" in ''|*[!0-9]*) dark=0 ;; esac
  if [ "$blue" -lt 800 ] && [ "$dark" -lt 200 ]; then
    echo 0; return
  fi
  if [ "$rc" != "0" ]; then echo 1; return; fi
  case "$pre" in ''|*[!0-9-]*) echo 0; return ;; esac
  case "$post" in ''|*[!0-9-]*) echo 0; return ;; esac
  d=$((post - pre)); [ "$d" -lt 0 ] && d=$((-d))
  if [ "$d" -gt 200 ]; then echo 1; else echo 0; fi
}
privacy_leak_in() { # $1 = diag text -> leaking needle or empty
  local n
  for n in synthetic nihao "$CANARY_FIXTURE_1" "$CANARY_FIXTURE_2"; do
    case "$1" in *"$n"*) echo "$n"; return ;; esac
  done
  echo ""
}
status_notdl_ok() { # $1 = settings dump-union text -> 1/0
  case "$1" in *"986 MB"*) ;; *) echo 0; return ;; esac
  case "$1" in
    *"Not downloaded"*) echo 1 ;;
    *) echo 0 ;;
  esac
}

download_outcome_ok() { # $1 start line $2 shard line $3 done line -> 1/0
  case "$1" in *"jevlocal: download start shards=11"*) ;; *) echo 0; return ;; esac
  case "$2" in *"jevlocal: shard start index="*) ;; *) echo 0; return ;; esac
  case "$3" in *"jevlocal: download done"*"reason=cancelled"*) ;; *) echo 0; return ;; esac
  echo 1
}

download_cancel_class() {
  # $1 start line $2 shard line AT CANCEL-TAP TIME
  # $3 done line -> ok/raced_ready/network/not_proven.
  # Run #98 race: the default-phase fetch finished before
  # the cancel tap could land (shard index=10 at tap time,
  # done READY reason=ok full bytes ~9s later, no cancel
  # requested diag) -- the cancellable window closed, so
  # true cancel was never exercised. That is INCONCLUSIVE
  # raced_ready, never a PASS: download_start_cancel stays
  # 0 and only reason=cancelled proves cancel. The shard
  # index must be the one captured BEFORE the tap attempt:
  # a cancel tapped early (index<=8) that still ends READY
  # means cancel was ignored or lost, which stays generic
  # not_proven, not excused as a race. Index>=9 (last two
  # shards / assembly+verify, where cancelRequested no
  # longer stops completion) + READY full bytes is the
  # race signature. READY with short bytes, a missing
  # start, or an unparsed shard index is not_proven.
  if [ "$(download_outcome_ok "$1" "$2" "$3")" = "1" ]; then
    echo ok; return
  fi
  case "$3" in
    *"jevlocal: download done"*"reason=network"*)
      echo network; return ;;
  esac
  case "$1" in
    *"jevlocal: download start shards=11 bytes=986054848"*) ;;
    *) echo not_proven; return ;;
  esac
  case "$3" in
    *"jevlocal: download done state=READY reason=ok bytes=986054848"*) ;;
    *) echo not_proven; return ;;
  esac
  if [[ "$2" =~ shard\ start\ index=([0-9]+) ]]; then
    [ "${BASH_REMATCH[1]}" -ge 9 ] && echo raced_ready || echo not_proven
  else
    echo not_proven
  fi
}

metered_dialog_text_ok() { # $1 = all-text of one dump -> 1/0
  # Product confirm dialog (jev_local_model_metered): title
  # is the download row title, message names the metered
  # network and the ~986 MB model, buttons OK/Cancel. Match
  # the message, never a bare OK (delete dialog has OK too).
  local zh_cn zh_tw ja
  zh_cn=$(printf '\345\275\223\345\211\215\347\275\221\347\273\234\350\256\241\350\264\271\357\274\214\346\234\252\347\241\256\350\256\244\345\211\215\344\270\215\344\270\213\350\275\275\347\272\246')
  zh_tw=$(printf '\347\233\256\345\211\215\347\266\262\350\267\257\350\250\210\350\262\273\357\274\214\346\234\252\347\242\272\350\252\215\345\211\215\344\270\215\344\270\213\350\274\211\347\264\204')
  ja=$(printf '\345\276\223\351\207\217\345\210\266\343\203\215\343\203\203\343\203\210\343\203\257\343\203\274\343\202\257\343\201\256\343\201\237\343\202\201')
  case "$1" in
    *"Metered network"*"986 MB"*) echo 1 ;;
    *"$zh_cn"*"986 MB"*) echo 1 ;;
    *"$zh_tw"*"986 MB"*) echo 1 ;;
    *"$ja"*"986"*) echo 1 ;;
    *) echo 0 ;;
  esac
}
refused_reason_of() { # $1 = refused diag line -> reason or empty
  case "$1" in
    *"jevlocal: download refused reason="*)
      local r="${1##*jevlocal: download refused reason=}"
      echo "${r%% *}" ;;
    *) echo "" ;;
  esac
}
download_wait_decision() {
  # $1 start-new 1/0 $2 refused-new 1/0 $3 refused reason
  # $4 metered-confirmed 1/0 $5 metered-dialog-visible 1/0
  # -> started/confirm/refused/wait. A metered refusal with
  # no dialog seen yet keeps waiting (the dialog follows
  # the diag line); only a non-metered refusal, or any
  # refusal after OK confirmation, ends the wait refused.
  if [ "$1" = "1" ]; then echo started; return; fi
  if [ "$5" = "1" ] && [ "$4" != "1" ]; then echo confirm; return; fi
  if [ "$2" = "1" ] && [ "$3" != "metered" ]; then echo refused; return; fi
  if [ "$2" = "1" ] && [ "$4" = "1" ]; then echo refused; return; fi
  echo wait
}

full_download_ok() {
  # $1 start line $2 done line $3 installed line
  # $4 distinct shard-start indices $5 verifying-new 1/0
  # -> 1/0. Fresh fetch (resume=0) must show all 11 shard
  # starts; a resumed fetch legitimately skips shards that
  # were already verified on disk, so >=1 plus the whole-
  # file verifying/installed/done anchors prove completion.
  case "$1" in
    *"jevlocal: download start shards=11 bytes=986054848"*) ;;
    *) echo 0; return ;;
  esac
  case "$2" in
    *"jevlocal: download done state=READY reason=ok bytes=986054848"*) ;;
    *) echo 0; return ;;
  esac
  case "$3" in
    *"jevlocal: model installed=1 bytes=986054848"*) ;;
    *) echo 0; return ;;
  esac
  [ "$5" = "1" ] || { echo 0; return; }
  case "$4" in ''|*[!0-9]*) echo 0; return ;; esac
  case "$1" in
    *"resume=0 "*) [ "$4" = "11" ] && echo 1 || echo 0 ;;
    *) [ "$4" -ge 1 ] && echo 1 || echo 0 ;;
  esac
}
download_done_class() { # $1 done line -> ok/fail/inconc
  case "$1" in
    *"reason=ok"*) echo ok ;;
    *"reason=checksum"*) echo fail ;;
    *) echo inconc ;;
  esac
}
status_ready_ok() { # $1 = settings dump-union text -> 1/0
  local ready_zh
  ready_zh=$(printf '\345\267\262\345\260\261\347\273\252')
  case "$1" in *"986 MB"*) ;; *) echo 0; return ;; esac
  case "$1" in
    *"Ready"*|*"$ready_zh"*) echo 1 ;;
    *) echo 0 ;;
  esac
}
local_done_class() { # $1 local done line -> ok/fallback/empty/bad
  local items fallback
  if [[ "$1" =~ items=([0-9]+)\ fallback=([01])\ filtered=[0-9]+\ loadMs=[0-9]+\ inferMs=[0-9]+ ]]; then
    items="${BASH_REMATCH[1]}"; fallback="${BASH_REMATCH[2]}"
  else
    echo bad; return
  fi
  if [ "$fallback" = "1" ]; then echo fallback; return; fi
  if [ "$items" -ge 1 ]; then echo ok; else echo empty; fi
}
local_failed_class() { # $1 local failed line -> fail/inconc
  case "$1" in
    *"reason=native"*|*"reason=not_wired"*|*"reason=model_missing"*)
      echo fail ;;
    *) echo inconc ;;
  esac
}
arrival_items_ok() { # $1 strategist arrival line -> 1/0
  if [[ "$1" =~ draft\ group=strategist\ arrived\ \+[0-9]+ms\ items=([0-9]+) ]]; then
    [ "${BASH_REMATCH[1]}" -ge 1 ] && echo 1 || echo 0
  else
    echo 0
  fi
}

# ---- spike151 infer diag helpers (offline-testable) ----
# Anchors verbatim from StrategistPerf.formatInferStats and
# StrategistProcessService stage=done/failed/warmup lines.
infer_field() { # $1 line $2 field -> integer value or empty
  if [[ "$1" =~ (^|[[:space:]])$2=(-?[0-9]+)([[:space:]]|$) ]]; then
    echo "${BASH_REMATCH[2]}"
  else
    echo ""
  fi
}
infer_stats_ok() { # $1 stage=done/failed line -> 1/0
  # All seven suffix anchors present and sane. threadsUsed
  # is batch/decode and must be >=1/1: 0/0 is the unmeasured
  # default (not_wired stats), not a real generation.
  local v
  for v in prefillMs prefillTokS decodeTokS \
      prefixCachedTokens prefillTokensActual; do
    case "$(infer_field "$1" "$v")" in
      ''|*[!0-9]*) echo 0; return ;;
    esac
  done
  v=$(infer_field "$1" ttftMs)
  case "$v" in ''|*[!0-9-]*) echo 0; return ;; esac
  [ "$v" -ge -1 ] || { echo 0; return; }
  if [[ "$1" =~ threadsUsed=([0-9]+)/([0-9]+) ]]; then
    [ "${BASH_REMATCH[1]}" -ge 1 ] && \
      [ "${BASH_REMATCH[2]}" -ge 1 ] && echo 1 || echo 0
  else
    echo 0
  fi
}
infer_rate_class() { # $1 stage line -> ok/slow/small/missing
  # Bench functional tier (dual-AI consult 2026-12-30):
  # prefillTokS>=10, judged only on a >=100-token actual
  # prefill; a short cached suffix makes the rate noisy
  # (small = anchors present, rate logged not gated).
  local rate actual
  [ "$(infer_stats_ok "$1")" = "1" ] || { echo missing; return; }
  rate=$(infer_field "$1" prefillTokS)
  actual=$(infer_field "$1" prefillTokensActual)
  if [ "$actual" -lt 100 ]; then echo small; return; fi
  [ "$rate" -ge 10 ] && echo ok || echo slow
}
# Run #96 bench fix: the warmup needle MUST end with a
# space. The product logs the stage=warmup line (carrying
# warmupPrefillMs) immediately followed by a stage=warmup-done
# ok=1 line (no anchor, by design); a needle without the
# trailing space matches both, so diag_last picked the
# warmup-done line and false-FAILed the anchor check.
WARMUP_NEEDLE="jevlocal: strategist stage=warmup "
diag_pick_last() { # $1 fixed string, stdin lines -> last match
  grep -F "$1" | tail -1
}
diag_pick_count() { # $1 fixed string, stdin lines -> match count
  grep -cF "$1" || true
}
warmup_diag_ok() { # $1 stage=warmup line -> 1/0
  # ok=1 line must carry the dummy-prefill timing anchor
  # and, spike153, the fixed-prefix token anchor (>=170 of
  # the measured 175; tokenizer-boundary slack).
  case "$1" in
    *"jevlocal: strategist stage=warmup "*" ok=1 "*) ;;
    *) echo 0; return ;;
  esac
  case "$(infer_field "$1" warmupPrefillMs)" in
    ''|*[!0-9]*) echo 0; return ;;
  esac
  local pt
  pt=$(infer_field "$1" warmupPrefixTokens)
  case "$pt" in ''|*[!0-9]*) echo 0; return ;; esac
  [ "$pt" -ge 170 ] || { echo 0; return; }
  case "$1" in *" warmupReason="*) echo 1 ;; *) echo 0 ;; esac
}
first_request_class() {
  # spike153: $1 prefixCachedTokens $2 realTokens
  # $3 prefillTokensActual $4 warmupPrefixTokens
  # -> ok/fail/inconc. Slimmed fixture prompt must stay
  # <=340 real tokens, the resident SYS prefix must be
  # reused (>=170 cached of 175 measured), and only the
  # variable suffix may pre-fill (actual <=170). Numeric
  # violations are a contradicted product anchor (fail);
  # unparsed or negative (tokenCount unavailable) is
  # inconclusive, never fabricated.
  local a
  for a in "$1" "$2" "$3" "$4"; do
    case "$a" in ''|*[!0-9-]*) echo inconc; return ;; esac
    case "$a" in -*) echo inconc; return ;; esac
  done
  if [ "$1" -ge 170 ] && [ "$2" -le 340 ] && \
     [ "$3" -le 170 ] && [ "$4" -ge 170 ]; then
    echo ok; return
  fi
  echo fail
}
cache_class() {
  # $1 cached2 $2 actual2 $3 actual1 $4 loadMs2
  # -> ok/fail/inconc. Second near-identical request: a
  # prefix hit with shrunken actual prefill proves reuse.
  # cached=0 after a reload (loadMs2>0: idle release or
  # process restart legitimately cold-clears KV) is
  # inconclusive; cached=0 with the model resident
  # (loadMs2=0) means the cache did not hit = FAIL.
  # Non-numeric input (anchors unparsed) is inconclusive,
  # never a fabricated verdict.
  local a
  for a in "$1" "$2" "$3" "$4"; do
    case "$a" in ''|*[!0-9]*) echo inconc; return ;; esac
  done
  if [ "$1" -gt 0 ] && [ "$2" -lt "$3" ]; then echo ok; return; fi
  if [ "$1" -eq 0 ] && [ "$4" -eq 0 ]; then echo fail; return; fi
  echo inconc
}

diag_cache_class() {
  # spike152 D+E: $1 cached1 $2 actual1 $3 prompt1
  # $4 cached2 $5 actual2 $6 hashEq(0/1) $7 cached3
  # $8 prompt3 -> ok/fail/inconc. Probe expectations
  # measured offline on the shipped GGUF tokenizer:
  # A=43 tokens, B=41, token common prefix=18. Run1 cold
  # after warmupPrefill reset: cached=0 actual=43 hard.
  # Run2 same probe hot: cached>=41 actual<=2 and greedy
  # output hash equal to Run1. Run3 forked: cached in
  # 16..20 (a faked full-length or zero hit is caught).
  # prompt1!=43 or prompt3!=41 = tokenizer drift = fail.
  # Non-numeric input is inconclusive, never fabricated.
  local a
  for a in "$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8"; do
    case "$a" in ''|*[!0-9]*) echo inconc; return ;; esac
  done
  if [ "$3" -ne 43 ] || [ "$8" -ne 41 ]; then echo fail; return; fi
  if [ "$1" -eq 0 ] && [ "$2" -eq 43 ] && \
     [ "$4" -ge 41 ] && [ "$5" -le 2 ] && [ "$6" -eq 1 ] && \
     [ "$7" -ge 16 ] && [ "$7" -le 20 ]; then
    echo ok; return
  fi
  echo fail
}

money_page_kind() { # $1 = all-text of one dump -> vk/home/other
  # Direct page classification for the money-switch search.
  # lib is_settings_home must NOT be used here: it matches
  # "User dictionary" case-insensitively, and Virtual
  # keyboard subpage summaries contain "user dictionary", so
  # run #90 read the VK subpage as home and never Backed out.
  # VK subpage = its title co-visible with a VK-only row
  # (self-test / JEV local model rows live only there; the
  # home list carries the Virtual keyboard ENTRY row but
  # never those rows, and never co-visible with the entry).
  local t="$1" money plugin_cat
  money=$(printf '\346\266\211\351\222\261\347\253\213\345\234\272')
  plugin_cat=$(printf '\346\217\222\344\273\266')
  case "$t" in
    *"APPEARANCE"*"Keyboard style"*|*"Appearance"*"Keyboard style"*)
      echo home; return ;;
  esac
  case "$t" in
    *"Virtual keyboard"*)
      case "$t" in
        *"self-test"*|*"JEV local"*|*"Glide typing"*)
          echo vk; return ;;
      esac ;;
  esac
  case "$t" in
    *"$money"*|*"$plugin_cat"*|*"API Key"*) echo home; return ;;
  esac
  echo other
}

if [ "${JEVLOCAL_OFFLINE_TEST:-0}" = "1" ]; then
  _pass=0; _fail=0
  _t() { # $1 label $2 got $3 want
    if [ "$2" = "$3" ]; then _pass=$((_pass + 1));
    else _fail=$((_fail + 1)); echo "OFFLINE FAIL $1 got=$2 want=$3"; fi
  }
  _good="jevlocal: selftest noSilentCloud=1 localFirst=1 cloudOptIn=1 moneyNever=1 moneyStance=1 moneyNormal=1 dlGate=1 shaRefuse=1 modelMissing=1 routeNone=1"
  _t selftest_good "$(selftest_flags_ok "$_good")" 1
  _t selftest_dl0 "$(selftest_flags_ok "${_good/dlGate=1/dlGate=0}")" 0
  _t selftest_missing "$(selftest_flags_ok "jevlocal: selftest dlGate=1")" 0
  _t route_default "$(route_line_ok "[Jev] strategist route=CLOUD_DEFAULT state=- swap=0" CLOUD_DEFAULT)" 1
  _t route_wrong "$(route_line_ok "strategist route=DEGRADED state=NOT_DOWNLOADED swap=0" CLOUD_DEFAULT)" 0
  _t degraded_ok "$(degraded_line_ok "strategist route=DEGRADED state=NOT_DOWNLOADED swap=0")" 1
  _t degraded_dl "$(degraded_line_ok "strategist route=DEGRADED state=DOWNLOADING swap=0")" 0
  _t privacy_clean "$(privacy_leak_in "strategist route=DEGRADED state=NOT_DOWNLOADED swap=0")" ""
  _t privacy_leak "$(privacy_leak_in "jevlocal: note $CANARY_FIXTURE_1")" "$CANARY_FIXTURE_1"
  _t status_ok "$(status_notdl_ok "Not downloaded - about 986 MB")" 1
  _t status_ready "$(status_notdl_ok "Ready - about 986 MB")" 0
  _vk=$(printf 'Virtual keyboard\nStatistics self-test\nthe Rime user dictionary is separate\nJEV local strategist model')
  _t page_vk_misfire "$(money_page_kind "$_vk")" vk
  _home=$(printf 'APPEARANCE\nKeyboard style\nVirtual keyboard\nUser dictionary')
  _t page_home_top "$(money_page_kind "$_home")" home
  _plug=$(printf '\346\217\222\344\273\266\nJEV\nAPI Key\n\346\266\211\351\222\261\347\253\213\345\234\272')
  _t page_home_plugin "$(money_page_kind "$_plug")" home
  _mid=$(printf 'Virtual keyboard\nGeneral\nClipboard')
  _t page_home_mid_not_vk "$(money_page_kind "$_mid")" other
  _t page_other "$(money_page_kind "Chrome")" other
  _t dl_ok "$(download_outcome_ok "jevlocal: download start shards=11 bytes=986054848" "jevlocal: shard start index=0 resume=0" "jevlocal: download done state=DOWNLOADING reason=cancelled")" 1
  _t dl_no_start "$(download_outcome_ok "jevlocal: download refused reason=metered" "jevlocal: shard start index=0" "jevlocal: download done reason=cancelled")" 0
  _t dl_network "$(download_outcome_ok "jevlocal: download start shards=11" "jevlocal: shard start index=0" "jevlocal: download done reason=network")" 0
  _t dl_no_shard "$(download_outcome_ok "jevlocal: download start shards=11" "" "jevlocal: download done reason=cancelled")" 0
  # Run #98 cancel race: shard index=10 already at tap
  # time, done READY full bytes, no cancelled outcome.
  _ds="jevlocal: download start shards=11 bytes=986054848 resume=0 metered=1"
  _dr="jevlocal: download done state=READY reason=ok bytes=986054848"
  _t dl_cancel_ok "$(download_cancel_class "$_ds" "jevlocal: shard start index=1 resume=0 append=0" "jevlocal: download done state=DOWNLOADING reason=cancelled bytes=210791315")" ok
  _t dl_cancel_raced10 "$(download_cancel_class "$_ds" "jevlocal: shard start index=10 resume=0 append=0" "$_dr")" raced_ready
  _t dl_cancel_raced9 "$(download_cancel_class "$_ds" "jevlocal: shard start index=9 resume=0 append=0" "$_dr")" raced_ready
  _t dl_cancel_early_ready_not_race "$(download_cancel_class "$_ds" "jevlocal: shard start index=2 resume=0 append=0" "$_dr")" not_proven
  _t dl_cancel_ready_short_bytes "$(download_cancel_class "$_ds" "jevlocal: shard start index=10 resume=0 append=0" "jevlocal: download done state=READY reason=ok bytes=123")" not_proven
  _t dl_cancel_no_start_ready "$(download_cancel_class "jevlocal: download refused reason=metered" "jevlocal: shard start index=10" "$_dr")" not_proven
  _t dl_cancel_shard_unparsed "$(download_cancel_class "$_ds" "" "$_dr")" not_proven
  _t dl_cancel_network "$(download_cancel_class "$_ds" "jevlocal: shard start index=3 resume=0 append=0" "jevlocal: download done state=DOWNLOADING reason=network bytes=123")" network
  _t dl_cancel_checksum_not_proven "$(download_cancel_class "$_ds" "jevlocal: shard start index=10 resume=0 append=0" "jevlocal: download done state=DOWNLOADING reason=checksum bytes=986054848")" not_proven
  _t metered_dialog_en "$(metered_dialog_text_ok "Download local strategist model Metered network: the ~986 MB model will not download without confirmation CANCEL OK")" 1
  _t metered_dialog_delete_not "$(metered_dialog_text_ok "Delete local strategist model Delete the local strategist model? CANCEL OK")" 0
  _t metered_dialog_no_size "$(metered_dialog_text_ok "Metered network CANCEL OK")" 0
  _t metered_dialog_zh "$(metered_dialog_text_ok "$(printf '\345\275\223\345\211\215\347\275\221\347\273\234\350\256\241\350\264\271\357\274\214\346\234\252\347\241\256\350\256\244\345\211\215\344\270\215\344\270\213\350\275\275\347\272\246 986 MB')")" 1
  _t refused_reason_metered "$(refused_reason_of "jevlocal: download refused reason=metered")" metered
  _t refused_reason_storage "$(refused_reason_of "[Jev] jevlocal: download refused reason=storage bytes=1")" storage
  _t refused_reason_none "$(refused_reason_of "jevlocal: download start shards=11")" ""
  _t wait_direct_start "$(download_wait_decision 1 0 "" 0 0)" started
  _t wait_metered_dialog "$(download_wait_decision 0 1 metered 0 1)" confirm
  _t wait_metered_no_dialog_yet "$(download_wait_decision 0 1 metered 0 0)" wait
  _t wait_storage_refused "$(download_wait_decision 0 1 storage 0 0)" refused
  _t wait_no_url_refused "$(download_wait_decision 0 1 no_url 0 0)" refused
  _t wait_refused_after_confirm "$(download_wait_decision 0 1 metered 1 0)" refused
  _t wait_nothing_yet "$(download_wait_decision 0 0 "" 0 0)" wait
  _t wait_start_after_confirm "$(download_wait_decision 1 1 metered 1 0)" started
  # Run #92 degraded panel shot: pre-tap blue_top=2090,
  # panel blue_n=3551 blue_top=1584 dark_n=849, kb_locate
  # rc=1 (cluster height 76px, not keyboard-shaped).
  _t panel_run92 "$(panel_shot_corroborates 2090 1584 1 3551 849)" 1
  _t panel_still_kb "$(panel_shot_corroborates 2090 2090 0 4668 902)" 0
  _t panel_kb_small_shift "$(panel_shot_corroborates 2090 2000 0 4668 902)" 0
  _t panel_kb_big_shift "$(panel_shot_corroborates 2090 1800 0 4668 902)" 1
  _t panel_blank_shot "$(panel_shot_corroborates 2090 0 1 0 0)" 0
  _t panel_dark_only "$(panel_shot_corroborates 2090 0 1 0 500)" 1
  _t panel_no_pre_top "$(panel_shot_corroborates "" "" 1 3551 849)" 1
  _t panel_kb_no_tops "$(panel_shot_corroborates "" "" 0 4668 902)" 0
  _fs="jevlocal: download start shards=11 bytes=986054848 resume=0 metered=0"
  _fd="jevlocal: download done state=READY reason=ok bytes=986054848"
  _fi="jevlocal: model installed=1 bytes=986054848"
  _t full_dl_ok "$(full_download_ok "$_fs" "$_fd" "$_fi" 11 1)" 1
  _t full_dl_missing_shard "$(full_download_ok "$_fs" "$_fd" "$_fi" 10 1)" 0
  _t full_dl_no_verify "$(full_download_ok "$_fs" "$_fd" "$_fi" 11 0)" 0
  _t full_dl_resume_ok "$(full_download_ok "${_fs/resume=0/resume=210791315}" "$_fd" "$_fi" 9 1)" 1
  _t full_dl_cancelled "$(full_download_ok "$_fs" "jevlocal: download done state=DOWNLOADING reason=cancelled bytes=210791315" "$_fi" 11 1)" 0
  _t full_dl_no_install "$(full_download_ok "$_fs" "$_fd" "jevlocal: model installed=0" 11 1)" 0
  _t done_class_ok "$(download_done_class "$_fd")" ok
  _t done_class_checksum "$(download_done_class "jevlocal: download done state=DOWNLOADING reason=checksum bytes=986054848")" fail
  _t done_class_network "$(download_done_class "jevlocal: download done state=DOWNLOADING reason=network bytes=123")" inconc
  _t ready_ok "$(status_ready_ok "Ready - about 986 MB")" 1
  _t ready_notdl "$(status_ready_ok "Not downloaded - about 986 MB")" 0
  _t local_done_ok "$(local_done_class "strategist local done gen=1 items=2 fallback=0 filtered=0 loadMs=3200 inferMs=8400")" ok
  _t local_done_fallback "$(local_done_class "strategist local done gen=1 items=1 fallback=1 filtered=2 loadMs=3200 inferMs=8400")" fallback
  _t local_done_empty "$(local_done_class "strategist local done gen=1 items=0 fallback=0 filtered=0 loadMs=3200 inferMs=8400")" empty
  _t local_done_bad "$(local_done_class "strategist local done gen=1 items=2")" bad
  _t local_failed_native "$(local_failed_class "strategist local failed gen=1 reason=native")" fail
  _t local_failed_timeout "$(local_failed_class "strategist local failed gen=1 reason=timeout")" inconc
  _t arrival_ok "$(arrival_items_ok "draft group=strategist arrived +12345ms items=2")" 1
  _t arrival_zero "$(arrival_items_ok "draft group=strategist arrived +12345ms items=0")" 0
  # spike151 infer diag: stage=done shape verbatim from
  # StrategistProcessService + formatInferStats suffix.
  _sd="jevlocal: strategist stage=done gen=3 epoch=1 outLen=120 loadMs=0 inferMs=12400 prefillMs=2000 prefillTokS=48 ttftMs=2050 decodeTokS=10 prefixCachedTokens=400 prefillTokensActual=97 threadsUsed=4/3"
  _t infer_stats_done_ok "$(infer_stats_ok "$_sd")" 1
  _t infer_field_rate "$(infer_field "$_sd" prefillTokS)" 48
  _t infer_field_ttft "$(infer_field "$_sd" ttftMs)" 2050
  _t infer_field_absent "$(infer_field "$_sd" nosuchField)" ""
  _t infer_stats_missing_suffix "$(infer_stats_ok "jevlocal: strategist stage=done gen=3 epoch=1 outLen=120 loadMs=0 inferMs=12400")" 0
  _t infer_stats_threads_zero "$(infer_stats_ok "${_sd/threadsUsed=4\/3/threadsUsed=0/0}")" 0
  _sf="jevlocal: strategist stage=failed gen=3 epoch=1 reason=cancelled loadMs=0 inferMs=40700 prefillMs=39000 prefillTokS=12 ttftMs=-1 decodeTokS=0 prefixCachedTokens=0 prefillTokensActual=497 threadsUsed=2/2"
  _t infer_stats_failed_ttft_neg "$(infer_stats_ok "$_sf")" 1
  _t infer_rate_ok "$(infer_rate_class "${_sd/prefillTokensActual=97/prefillTokensActual=497}")" ok
  _t infer_rate_slow "$(infer_rate_class "${_sf/prefillTokS=12/prefillTokS=6}")" slow
  _t infer_rate_floor_edge "$(infer_rate_class "${_sf/prefillTokS=12/prefillTokS=10}")" ok
  _t infer_rate_small_suffix "$(infer_rate_class "$_sd")" small
  _t infer_rate_missing "$(infer_rate_class "jevlocal: strategist stage=failed gen=3 reason=native loadMs=0 inferMs=0")" missing
  _wu="jevlocal: strategist stage=warmup epoch=1 ok=1 loadMs=553 reason= warmupPrefillMs=812 warmupPrefixTokens=175 warmupReason="
  _t warmup_diag_ok "$(warmup_diag_ok "$_wu")" 1
  _t warmup_diag_missing_ms "$(warmup_diag_ok "jevlocal: strategist stage=warmup epoch=1 ok=1 loadMs=553 reason=")" 0
  _t warmup_diag_not_ok "$(warmup_diag_ok "${_wu/ok=1/ok=0}")" 0
  # Run #96 regression: warmup line then warmup-done line;
  # the needle must count/pick only the true warmup line.
  _wd="jevlocal: strategist stage=warmup-done ok=1"
  _t warmup_needle_count_excludes_done "$(printf '%s\n%s\n' "$_wu" "$_wd" | diag_pick_count "$WARMUP_NEEDLE")" 1
  _t warmup_pick_last_true_line "$(printf '%s\n%s\n' "$_wu" "$_wd" | diag_pick_last "$WARMUP_NEEDLE")" "$_wu"
  _t warmup_pick_last_diag_ok "$(warmup_diag_ok "$(printf '%s\n%s\n' "$_wu" "$_wd" | diag_pick_last "$WARMUP_NEEDLE")")" 1
  _t warmup_done_alone_no_match "$(printf '%s\n' "$_wd" | diag_pick_count "$WARMUP_NEEDLE")" 0
  _t cache_hit_shrunk "$(cache_class 400 97 497 0)" ok
  _t cache_no_hit_resident "$(cache_class 0 497 497 0)" fail
  _t cache_no_hit_reloaded "$(cache_class 0 497 497 553)" inconc
  _t cache_hit_not_shrunk "$(cache_class 10 497 497 0)" inconc
  _t cache_unparsed "$(cache_class "" 97 497 0)" inconc
  _t diag_cache_ok "$(diag_cache_class 0 43 43 42 1 1 18 41)" ok
  _t diag_cache_cold_not_cold "$(diag_cache_class 5 38 43 42 1 1 18 41)" fail
  _t diag_cache_hash_diff "$(diag_cache_class 0 43 43 42 1 0 18 41)" fail
  _t diag_cache_fork_fake_full "$(diag_cache_class 0 43 43 42 1 1 41 41)" fail
  _t diag_cache_fork_zero "$(diag_cache_class 0 43 43 42 1 1 0 41)" fail
  _t diag_cache_tokenizer_drift "$(diag_cache_class 0 40 40 39 1 1 18 41)" fail
  _t diag_cache_unparsed "$(diag_cache_class "" 43 43 42 1 1 18 41)" inconc
  _t warmup_prefix_missing "$(warmup_diag_ok "jevlocal: strategist stage=warmup epoch=1 ok=1 loadMs=553 reason= warmupPrefillMs=812 warmupReason=")" 0
  _t warmup_prefix_low "$(warmup_diag_ok "${_wu/warmupPrefixTokens=175/warmupPrefixTokens=0}")" 0
  _t first_req_ok "$(first_request_class 175 297 122 175)" ok
  _t first_req_edge "$(first_request_class 170 340 170 170)" ok
  _t first_req_cached_low "$(first_request_class 0 297 297 175)" fail
  _t first_req_real_high "$(first_request_class 175 501 326 175)" fail
  _t first_req_actual_high "$(first_request_class 175 340 171 175)" fail
  _t first_req_prefix_low "$(first_request_class 175 297 122 0)" fail
  _t first_req_unparsed "$(first_request_class "" 297 122 175)" inconc
  _t first_req_real_neg "$(first_request_class 175 -1 122 175)" inconc
  echo "JEVLOCAL_OFFLINE pass=$_pass fail=$_fail"
  [ "$_fail" = "0" ]
  exit $?
fi

log ""
FULL_MODE="${JEVLOCAL_FULL:-0}"
CHECK_NAME="jevlocal"
[ "$FULL_MODE" = "1" ] && CHECK_NAME="jevlocalfull"
log "=== CHECK $CHECK_NAME (spike149 item 9 local strategist, full=$FULL_MODE) ==="
EXPECT_VERSION="${JEVLOCAL_EXPECT_VERSION:-3.32.153 (20270242)}"
log "expected version: $EXPECT_VERSION (sentinel flip is a push-round whole-script action; new criteria need the spike151 package, old package expected FAIL/INCONCLUSIVE)"
log "JEVLOCAL_EXPECT_DEGRADED $ANCHOR_DEGRADED"
log "JEVLOCAL_EXPECT_LABELS persona_cloud=[$ANCHOR_LABEL_PERSONA_CLOUD] strategist_local=[$ANCHOR_LABEL_STRATEGIST_LOCAL] strategist_cloud=[$ANCHOR_LABEL_STRATEGIST_CLOUD] (default panel: no source labels)"
VERDICT_DONE=0
_jevlocal_on_exit() {
  [ "${VERDICT_DONE:-0}" = "1" ] || log "VERDICT $CHECK_NAME: INCONCLUSIVE (script aborted before verdict section; see log above)"
}
trap _jevlocal_on_exit EXIT

read -r SW SH <<<"$(screen_size)"
case "${SW}${SH}" in *[!0-9]*|"") SW=1080; SH=2400 ;; esac
CX=$((SW / 2))
STATUS_FILE="/sdcard/Android/data/$PKG/cache/jev/jevstatus.txt"
FAIL_REASONS=""
INCONC_REASONS=""
add_fail() { FAIL_REASONS="$FAIL_REASONS $1"; log "jevlocal FAIL anchor: $1"; }
add_inconc() { INCONC_REASONS="$INCONC_REASONS $1"; log "jevlocal INCONCLUSIVE anchor: $1"; }

shot_log() {
  local bytes sha
  bytes=$(wc -c <"$EV/$1.png" 2>/dev/null || echo 0)
  sha=$(sha256sum "$EV/$1.png" 2>/dev/null | cut -d' ' -f1)
  log "JEVLOCAL_SHOT $1.png bytes=$bytes sha256=$sha"
}
diag_count() {
  local n
  n=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | diag_pick_count "$1")
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  echo "$n"
}
diag_last() { # $1 fixed string -> last matching line
  adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | diag_pick_last "$1"
}
dump_diag() { # $1 label
  log "JEVLOCAL_DIAG_DUMP begin ($1)"
  adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | \
    grep -E "jevlocal:|strategist route=|strategist local|draft group=" | tail -40 | \
    while IFS= read -r line; do log "JEVLOCAL_DIAG $line"; done
  log "JEVLOCAL_DIAG_DUMP end ($1)"
}
# Wait for a download tap to start, confirming the metered
# dialog with OK when it appears (run #94: both the phase-3
# and phase-7 taps were blocked by it). Direct start (runs
# #92/#93) never dumps UI: the dialog probe only runs after
# a NEW refused diag line, which the product logs before
# showing the dialog. Confirmation grants a fresh budget
# (it is a new attemptModelDownload(allowMetered=true)).
# Sets DL_WAIT_RESULT=started/refused/timeout and
# METERED_CONFIRMED=0/1. Criteria unchanged: callers keep
# their started / no_url-FAIL / refused-INCONCLUSIVE split.
DL_WAIT_RESULT="timeout"
METERED_CONFIRMED=0
wait_download_start() { # $1 label $2 start-base $3 refused-base $4 budget-s
  local label="$1" start_base="$2" refused_base="$3" budget="$4"
  local waited=0 decision start_new refused_new reason dialog txt pre_refused
  DL_WAIT_RESULT="timeout"; METERED_CONFIRMED=0
  while [ "$waited" -lt "$budget" ]; do
    start_new=0; refused_new=0; reason=""; dialog=0
    [ "$(diag_count "jevlocal: download start shards=11")" -gt "$start_base" ] && start_new=1
    if [ "$(diag_count "jevlocal: download refused reason=")" -gt "$refused_base" ]; then
      refused_new=1
      reason="$(refused_reason_of "$(diag_last "jevlocal: download refused reason=")")"
    fi
    if [ "$start_new" != "1" ] && [ "$refused_new" = "1" ] && \
       [ "$reason" = "metered" ] && [ "$METERED_CONFIRMED" != "1" ]; then
      dump_ui "${label}_metered_probe"
      txt="$($UI all-text "$EV/${label}_metered_probe.xml" 2>/dev/null)"
      dialog="$(metered_dialog_text_ok "$txt")"
    fi
    decision="$(download_wait_decision "$start_new" "$refused_new" \
      "$reason" "$METERED_CONFIRMED" "$dialog")"
    case "$decision" in
      started)
        DL_WAIT_RESULT="started"
        log "jevlocal download wait ($label): started metered_confirmed=$METERED_CONFIRMED waited=${waited}s"
        return 0 ;;
      refused)
        DL_WAIT_RESULT="refused"
        log "jevlocal download wait ($label): refused reason=$reason metered_confirmed=$METERED_CONFIRMED waited=${waited}s"
        return 0 ;;
      confirm)
        snap "${label}_metered_dialog"; shot_log "${label}_metered_dialog"
        # Capture the refused count BEFORE tapping OK: the
        # metered line stays in diag forever, and a fast
        # post-OK refusal must not be baselined over.
        pre_refused=$(diag_count "jevlocal: download refused reason=")
        if find_tap "$EV/${label}_metered_probe.xml" "^OK$|^\u786e\u5b9a$"; then
          METERED_CONFIRMED=1
          refused_base="$pre_refused"
          waited=0
          log "jevlocal download wait ($label): metered dialog confirmed with OK (allowMetered=true), waiting again for download start"
          sleep 2
          continue
        fi
        log "jevlocal download wait ($label): metered dialog visible but OK not tappable, retrying"
        ;;
    esac
    sleep 2; waited=$((waited + 2))
  done
  # Budget spent: one last start check before timeout.
  if [ "$(diag_count "jevlocal: download start shards=11")" -gt "$start_base" ]; then
    DL_WAIT_RESULT="started"
  fi
  log "jevlocal download wait ($label): result=$DL_WAIT_RESULT metered_confirmed=$METERED_CONFIRMED budget=${budget}s"
  return 0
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
FS_CHECKED_BEFORE="unknown"
set_switch() { # $1 title regex $2 en substring $3 true/false $4 label
  local re="$1" needle="$2" want="$3" label="$4"
  local i marker dir="up" top_passes=0 prev_hash="" hash checked
  FS_CHECKED_AFTER="unknown"
FS_CHECKED_BEFORE="unknown"
  adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  local vk_open=0 backs=0
  for i in $(seq 1 40); do
    dump_ui "jevlocal_vk_nav_${label}_$i"
    if $UI find-text "$EV/jevlocal_vk_nav_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      vk_open=1; log "scene switch row visible ($label nav pass $i)"; break
    fi
    if find_tap "$EV/jevlocal_vk_nav_${label}_$i.xml" "^Virtual keyboard$|\u865a\u62df\u952e\u76d8|\u865b\u64ec\u9375\u76e4"; then
      vk_open=1; log "virtual keyboard page opened ($label nav pass $i)"; sleep 2; break
    fi
    marker="$(settings_subpage_marker "$EV/jevlocal_vk_nav_${label}_$i.xml")"
    if [ -n "$marker" ] && [ "$marker" != "virtual-keyboard" ] && [ "$backs" -lt 4 ]; then
      backs=$((backs + 1))
      log "phrase nav ($label pass $i): subpage marker=$marker - Back to root ($backs/4)"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2; continue
    fi
    hash="$(sha256sum "$EV/jevlocal_vk_nav_${label}_$i.xml" 2>/dev/null | cut -d' ' -f1)"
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
    dump_ui "jevlocal_vk_row_${label}_$i"
    if $UI find-text "$EV/jevlocal_vk_row_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      if ! center_row "jevlocal_vk_row_${label}_$i" "$needle" "$label"; then
        # run18: collection title above viewport, only the Apply
        # row summary ("Let scene categories nudge...") matched
        # the unanchored regex; tapping hit Apply. Never tap on
        # unknown - scroll toward top and keep searching.
        log "scene switch row not centerable ($label pass $i) - not tapping, search upward"
        scroll_settings_toward_top "$CX" "$SH"
        continue
      fi
      if ! $UI find-text "$EV/jevlocal_vk_row_${label}_$i.xml" "$re" >/dev/null 2>&1; then
        log "scene switch row lost while centering ($label pass $i) - keep searching"
        continue
      fi
      checked=$(switch_checked "jevlocal_vk_row_${label}_$i" "$needle")
      if [ "$checked" = "unknown" ]; then
        log "scene switch checked unknown ($label pass $i) - not tapping, keep searching"
        scroll_settings_toward_top "$CX" "$SH"
        continue
      fi
      FS_CHECKED_BEFORE="$checked"
      log "scene switch row found ($label pass $i) checked=$checked want=$want"
      snap "jevlocal_switch_${label}_before"; shot_log "jevlocal_switch_${label}_before"
      if [ "$checked" = "$want" ]; then
        FS_CHECKED_AFTER="$checked"
        log "scene switch already $want ($label) - not tapping"
        return 0
      fi
      if find_tap "$EV/jevlocal_vk_row_${label}_$i.xml" "$re"; then
        sleep 2
        local r
        for r in 1 2 3; do
          dump_ui "jevlocal_switch_${label}_after"
          center_row "jevlocal_switch_${label}_after" "$needle" "${label}_after" || true
          FS_CHECKED_AFTER=$(switch_checked "jevlocal_switch_${label}_after" "$needle")
          log "scene switch after tap ($label readback $r) checked=$FS_CHECKED_AFTER want=$want"
          [ "$FS_CHECKED_AFTER" = "$want" ] && break
          sleep 1
        done
        snap "jevlocal_switch_${label}_after"; shot_log "jevlocal_switch_${label}_after"
        return 0
      fi
      log "scene switch row tap failed ($label pass $i)"; return 1
    fi
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  log "scene switch row NOT found on virtual keyboard page ($label)"
  return 1
}


tap_settings_row() { # $1 title regex $2 en needle $3 label
  local re="$1" needle="$2" label="$3" i
  adb shell am start -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
  sleep 3
  # Reuse switch navigation shape: if the row is not visible, open
  # Virtual keyboard first (same search as set_switch, condensed
  # by searching for the row while scrolling both pages).
  for i in $(seq 1 40); do
    dump_ui "jevlocal_row_nav_${label}_$i"
    if $UI find-text "$EV/jevlocal_row_nav_${label}_$i.xml" "$re" >/dev/null 2>&1; then
      center_row "jevlocal_row_nav_${label}_$i" "$needle" "$label" || true
      if find_tap "$EV/jevlocal_row_nav_${label}_$i.xml" "$re"; then
        log "settings row tapped ($label pass $i)"
        sleep 2
        snap "jevlocal_row_${label}"; shot_log "jevlocal_row_${label}"
        return 0
      fi
    fi
    if find_tap "$EV/jevlocal_row_nav_${label}_$i.xml" "^Virtual keyboard$|\u865a\u62df\u952e\u76d8|\u865b\u64ec\u9375\u76e4"; then
      log "virtual keyboard page opened ($label nav pass $i)"
      sleep 2
      continue
    fi
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  log "settings row NOT found ($label)"
  return 1
}



# ---------- settings union + money switch helpers ----------
# Collect visible settings texts while scrolling down the
# current page; union file is the row-presence evidence
# (settings rows are app-window nodes, unlike the IME panel).
collect_union() { # $1 label $2 max scrolls $3 stop-regex
  local label="$1" max="$2" stop="$3" i
  : >"$EV/jevlocal_union_${label}.txt"
  for i in $(seq 1 "$max"); do
    dump_ui "jevlocal_union_${label}_$i"
    $UI all-text "$EV/jevlocal_union_${label}_$i.xml" >>"$EV/jevlocal_union_${label}.txt" 2>/dev/null
    if [ -n "$stop" ] && grep -qE "$stop" "$EV/jevlocal_union_${label}.txt"; then
      log "union $label: stop pattern seen at pass $i"
      return 0
    fi
    scroll_settings_toward_bottom "$CX" "$SH"
  done
  log "union $label: $max passes done"
  return 0
}
union_has() { # $1 label $2 fixed string
  grep -qF "$2" "$EV/jevlocal_union_$1.txt" 2>/dev/null
}

# Money-stance switch: descriptor label is long Chinese, so
# match by prefix substring (switch_checked fullmatches).
# Echoes true/false/unknown for the switch nearest the row.
money_switch_state() { # $1 dump basename
  python3 - "$EV/$1.xml" <<'PY' 2>/dev/null || echo unknown
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception:
    print("unknown"); raise SystemExit
needle = "\u6d89\u94b1\u7acb\u573a"
def cy(n):
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds") or "")
    return (int(m.group(2)) + int(m.group(4))) // 2 if m else None
ty = None
for n in root.iter():
    if needle in (n.get("text") or ""):
        ty = cy(n); break
if ty is None:
    print("unknown"); raise SystemExit
best = None
for n in root.iter():
    if (n.get("class") or "").endswith(("Switch", "CheckBox")):
        y = cy(n)
        if y is None: continue
        d = abs(y - ty)
        if best is None or d < best[0]:
            best = (d, n.get("checked") or "unknown")
print(best[1] if best and best[0] <= 220 else "unknown")
PY
}

# ---------- panel flow (check_jev shape, route-anchored) ----------
FIXTURE_URL="https://test.5202014.xyz/fixture/jev-chat/view#preset=types-mixed"
open_fixture() { # $1 label -> 0 fixture marker seen
  local label="$1" launch i t
  reset_ime_process "jevlocal_$label"
  for launch in 1 2 3; do
    adb shell "am start -a android.intent.action.VIEW -d '$FIXTURE_URL' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1
    sleep 4
    for i in 1 2 3 4 5 6; do
      dump_ui "jevlocal_fixture_${label}_${launch}_$i"
      if anr_present "$EV/jevlocal_fixture_${label}_${launch}_$i.xml"; then
        clear_anr "$EV/jevlocal_fixture_${label}_${launch}_$i.xml" "jevlocal_fixture_${label}" || true
      fi
      for t in "Use without an account" "Accept & continue" "No thanks" "Not now"; do
        if find_tap "$EV/jevlocal_fixture_${label}_${launch}_$i.xml" "$t"; then sleep 2; break; fi
      done
      if $UI find-text "$EV/jevlocal_fixture_${label}_${launch}_$i.xml" "\u660e\u5929\u8bb0\u5f97\u5e26\u7968|\u606d\u559c\u53d1\u8d22" >/dev/null 2>&1; then
        log "jevlocal fixture marker seen ($label launch $launch pass $i)"
        return 0
      fi
      sleep 2
    done
  done
  snap "jevlocal_fixture_fail_$label"; shot_log "jevlocal_fixture_fail_$label"
  log "jevlocal fixture marker NOT seen ($label fg=$(fg_package))"
  return 1
}
focus_fixture_input() { # $1 label
  dump_ui "jevlocal_input_$1"
  if $UI find-text "$EV/jevlocal_input_$1.xml" "Chinese \(Simplified\)" >/dev/null 2>&1; then
    tap_xy $((SW * 93 / 100)) $((SH - 133)); sleep 2
    dump_ui "jevlocal_input_$1"
  fi
  local xy
  xy=$($UI find-text "$EV/jevlocal_input_$1.xml" "\u53d1\u9001" 2>/dev/null || true)
  if is_xy "$xy"; then
    local sx sy; read -r sx sy <<<"$xy"
    tap_xy $((SW * 42 / 100)) "$sy"
  else
    tap_xy $((SW * 42 / 100)) $((SH - 140))
  fi
  sleep 3
}
kb_visible_shot() { # $1 shot basename
  assert_default_ime "jevlocal_kb:$1" || return 1
  kb_locate_shot "$1" "$SH"
}
# Run one panel round and wait for the route diag line.
# $1 label $2 expected route; sets PANEL_ROUTE_LINE.
# rc 0 route seen, 2 not reached (bench/cloud), 3 wrong route.
PANEL_ROUTE_LINE=""
run_panel() {
  local label="$1" expect="$2"
  local base_route base_items0 base_local waited=0
  local pre_tap_top="" tap_verified=1 route_deadline=150
  local kb_rc corroborated
  base_route=$(diag_count "strategist route=")
  base_items0=$(diag_count "draft group=strategist arrived")
  base_local=$(diag_count "strategist local done")
  PANEL_ROUTE_LINE=""
  if ! open_fixture "$label"; then return 2; fi
  local i kb=0
  for i in 1 2 3 4 5; do
    snap "jevlocal_kbprobe_${label}_$i"
    if kb_visible_shot "jevlocal_kbprobe_${label}_$i"; then kb=1; break; fi
    focus_fixture_input "${label}_$i"
  done
  if [ "$kb" != "1" ]; then
    log "jevlocal panel $label: keyboard not verified visible"
    return 2
  fi
  consent_pregrant "jevlocal_$label"
  snap "jevlocal_fixture_$label"; shot_log "jevlocal_fixture_$label"
  pre_tap_top="${KB_LOC_TOP:-}"
  log "jevlocal panel $label pre-tap blue_top=${pre_tap_top:-none} base_route=$base_route"
  if ! tap_toolbar_pm "$SW" "$SH" 750 "jevlocal AI toolbar $label" "jevlocal_toolbar_probe_$label"; then
    # Run #92: an unverified tap may already have opened the
    # panel (immediate shot still keyboard -> NO_TRANSITION,
    # later measures read the open panel as invalid). Do not
    # abandon the round here and do not tap again blindly:
    # wait for a NEW route diag line, then require panel
    # shot corroboration below. If the tap truly missed, no
    # route line appears and the round stays not-reached.
    tap_verified=0; route_deadline=90
    log "jevlocal panel $label: AI toolbar tap unverified - delayed diag+shot recheck up to ${route_deadline}s (run92 recovery; no second blind tap)"
  fi
  while [ "$waited" -lt "$route_deadline" ]; do
    if [ "$(diag_count "strategist route=")" -gt "$base_route" ]; then
      PANEL_ROUTE_LINE=$(diag_last "strategist route=")
      log "jevlocal panel $label route line: $PANEL_ROUTE_LINE"
      sleep 8
      snap "jevlocal_panel_$label"; shot_log "jevlocal_panel_$label"
      sleep 6
      snap "jevlocal_panel_${label}_settled"; shot_log "jevlocal_panel_${label}_settled"
      log "jevlocal panel $label strategist arrivals base=$base_items0 now=$(diag_count "draft group=strategist arrived") last=[$(diag_last "draft group=strategist arrived")] local_done base=$base_local now=$(diag_count "strategist local done")"
      if [ "$tap_verified" != "1" ]; then
        # Recovery corroboration: diag route alone does not
        # pass the round; a panel shot (first, else settled
        # re-shot 6s later) must show the panel replaced the
        # keyboard. Still-keyboard shots -> not-reached.
        corroborated=0
        kb_locate_shot "jevlocal_panel_$label" "$SH"; kb_rc=$?
        log "jevlocal panel $label recovery shot1 kb_rc=$kb_rc blue_n=${KB_LOC_N:-} blue_top=${KB_LOC_TOP:-} dark_n=${KB_LOC_DARK:-} pre_tap_top=${pre_tap_top:-none}"
        if [ "$(panel_shot_corroborates "$pre_tap_top" "${KB_LOC_TOP:-}" "$kb_rc" "${KB_LOC_N:-}" "${KB_LOC_DARK:-}")" = "1" ]; then
          corroborated=1
        else
          kb_locate_shot "jevlocal_panel_${label}_settled" "$SH"; kb_rc=$?
          log "jevlocal panel $label recovery shot2 kb_rc=$kb_rc blue_n=${KB_LOC_N:-} blue_top=${KB_LOC_TOP:-} dark_n=${KB_LOC_DARK:-} pre_tap_top=${pre_tap_top:-none}"
          if [ "$(panel_shot_corroborates "$pre_tap_top" "${KB_LOC_TOP:-}" "$kb_rc" "${KB_LOC_N:-}" "${KB_LOC_DARK:-}")" = "1" ]; then
            corroborated=1
          fi
        fi
        if [ "$corroborated" != "1" ]; then
          log "jevlocal panel $label: route diag seen after unverified tap but panel shots still show plain keyboard - not corroborated, not-reached"
          dump_diag "panel_${label}_uncorroborated"
          return 2
        fi
        log "jevlocal panel $label: unverified tap recovered - new route diag + panel shot corroborate panel open"
      fi
      if [ "$(route_line_ok "$PANEL_ROUTE_LINE" "$expect")" = "1" ]; then
        return 0
      fi
      return 3
    fi
    # Screen-capture consent dialog (first capture only):
    # dump may be empty while it is up; tap Start now if seen.
    dump_ui "jevlocal_consent_${label}"
    if find_tap "$EV/jevlocal_consent_${label}.xml" "^Start now$|^\u5f00\u59cb$"; then
      log "jevlocal panel $label: consent approved at ${waited}s"
    fi
    sleep 5; waited=$((waited + 5))
  done
  snap "jevlocal_panel_${label}_timeout"; shot_log "jevlocal_panel_${label}_timeout"
  log "jevlocal panel $label: no new route line in ${route_deadline}s tap_verified=$tap_verified (judge/vision/cloud never reached drafting, or AI tap missed)"
  dump_diag "panel_${label}_timeout"
  return 2
}

# ---------- phase 1: keyboard up (host page) ----------
KB_OK=0
open_host_page() {
  local url="data:text/html,<meta name=viewport content=\"width=device-width\"><h1>SCENE%48OST</h1><input type=text placeholder=SCENE%5FINPUT autofocus style=\"display:block;font-size:40px;width:92%;height:250px\">"
  adb shell "am start -a android.intent.action.VIEW -d '$url' -n com.android.chrome/com.google.android.apps.chrome.Main" >/dev/null 2>&1
  sleep 4
  tap_xy "$CX" $((SH / 4)); sleep 2
}
open_host_page
if wait_kb jevlocal_off; then KB_OK=1; fi
[ "$KB_OK" = "1" ] || add_inconc "keyboard-not-up"

# ---------- phase 2: default switches off ----------
DEFAULT_OFF_OK=0; FALLBACK_OFF_OK=0
LOCAL_RE='^JEV local reply$|^JEV \u672c\u5730\u56de\u590d$'
LOCAL_NEEDLE='JEV local reply|JEV \u672c\u5730\u56de\u590d'
FB_RE='^JEV cloud fallback$|^JEV \u4e91\u7aef\u515c\u5e95$'
FB_NEEDLE='JEV cloud fallback|JEV \u4e91\u7aef\u515c\u5e95'
if set_switch "$LOCAL_RE" "$LOCAL_NEEDLE" false local_off; then
  log "jevlocal local switch before=$FS_CHECKED_BEFORE after=$FS_CHECKED_AFTER"
  if [ "$FS_CHECKED_BEFORE" = "false" ]; then DEFAULT_OFF_OK=1
  elif [ "$FS_CHECKED_BEFORE" = "true" ]; then add_fail "local-switch-default-on"
  else add_inconc "local-switch-before-unknown"; fi
else
  add_inconc "local-switch-not-found"
fi
if set_switch "$FB_RE" "$FB_NEEDLE" false fallback_off; then
  log "jevlocal fallback switch before=$FS_CHECKED_BEFORE after=$FS_CHECKED_AFTER"
  if [ "$FS_CHECKED_BEFORE" = "false" ]; then FALLBACK_OFF_OK=1
  elif [ "$FS_CHECKED_BEFORE" = "true" ]; then add_fail "fallback-switch-default-on"
  else add_inconc "fallback-switch-before-unknown"; fi
else
  add_inconc "fallback-switch-not-found"
fi

# ---------- phase 3: model rows + download start/cancel + delete ----------
SETTINGS_ROWS_OK=0; STATUS_OK=0; DOWNLOAD_OK=0; DELETE_DIALOG_OK=0
STATUS_RE='^JEV local strategist model$|^JEV \u672c\u5730\u519b\u5e08\u6a21\u578b$'
DOWNLOAD_RE='^Download local strategist model$|^\u4e0b\u8f7d\u672c\u5730\u519b\u5e08\u6a21\u578b$'
CANCEL_DL_RE='^Cancel download$|^\u53d6\u6d88\u4e0b\u8f7d$'
DELETE_RE='^Delete local strategist model$|^\u5220\u9664\u672c\u5730\u519b\u5e08\u6a21\u578b$'
collect_union model 14 "Delete local strategist model|986 MB"
if union_has model "JEV local strategist model" && \
   union_has model "Download local strategist model" && \
   union_has model "Delete local strategist model"; then
  SETTINGS_ROWS_OK=1
elif grep -q "986 MB" "$EV/jevlocal_union_model.txt" 2>/dev/null; then
  # zh-locale titles: rows proven by the size summary line;
  # adjudicator confirms titles on the shot.
  SETTINGS_ROWS_OK=1
  log "jevlocal model rows: zh titles, proven via 986 MB summary in union"
else
  add_inconc "model-rows-not-in-union"
fi
UNION_TEXT=$(cat "$EV/jevlocal_union_model.txt" 2>/dev/null)
if [ "$(status_notdl_ok "$UNION_TEXT")" = "1" ]; then
  STATUS_OK=1
elif printf '%s' "$UNION_TEXT" | grep -q "986 MB" && \
     printf '%s' "$UNION_TEXT" | grep -q "$(printf '\346\234\252\344\270\213\350\275\275')"; then
  STATUS_OK=1
  log "jevlocal status row: zh not-downloaded + 986 MB in union"
else
  log "jevlocal status row not proven not-downloaded/986MB in union"
  add_inconc "status-row-not-proven"
fi
snap jevlocal_settings_model; shot_log jevlocal_settings_model

# spike150: start the real shard download, prove the first
# shard fetch begins, then cancel -- never pull all 986 MB
# on the bench. Metered/storage refusal or bench-egress
# network failure is INCONCLUSIVE; no_url is a FAIL.
DL_START_BASE=$(diag_count "jevlocal: download start shards=11")
DL_REFUSED_BASE=$(diag_count "jevlocal: download refused reason=")
DL_DONE_BASE=$(diag_count "jevlocal: download done")
DL_STARTED=0
if tap_settings_row "$DOWNLOAD_RE" "Download local strategist model" model_download; then
  wait_download_start jevlocal_download "$DL_START_BASE" "$DL_REFUSED_BASE" 30
  if [ "$(diag_count "jevlocal: download start shards=11")" -gt "$DL_START_BASE" ]; then
    DL_STARTED=1
    waited=0
    while [ "$waited" -lt 30 ] && \
          [ "$(diag_count "jevlocal: shard start index=")" -lt 1 ] && \
          [ "$(diag_count "jevlocal: download done")" -le "$DL_DONE_BASE" ]; do
      sleep 2; waited=$((waited + 2))
    done
    # Cancel fast path (run #98 race): the settings page is
    # already foreground, so tap Cancel from one fresh dump
    # instead of tap_settings_row (activity relaunch + 3s
    # sleep + nav dump), and snap only after the tap
    # attempt -- every pre-tap second shrinks the
    # cancellable window on a fast bench network. Capture
    # the shard line BEFORE tapping: download_cancel_class
    # excuses READY as a race only when the fetch was
    # already at index>=9 at tap time. Fall back to the
    # row search only if the fast tap misses and the
    # download has not already finished.
    dump_ui jevlocal_downloading_after
    DL_SHARD_AT_CANCEL=$(diag_last "jevlocal: shard start index=")
    DL_CANCEL_TAPPED=0
    if find_tap "$EV/jevlocal_downloading_after.xml" "$CANCEL_DL_RE"; then
      DL_CANCEL_TAPPED=1
      log "jevlocal cancel tapped via fast path; shard at tap=[$DL_SHARD_AT_CANCEL]"
    elif [ "$(diag_count "jevlocal: download done")" -le "$DL_DONE_BASE" ] && \
         tap_settings_row "$CANCEL_DL_RE" "Cancel download" model_cancel_dl; then
      DL_CANCEL_TAPPED=1
      log "jevlocal cancel tapped via row search; shard at tap=[$DL_SHARD_AT_CANCEL]"
    else
      log "jevlocal cancel row not tappable (already finished or row gone); shard at tap=[$DL_SHARD_AT_CANCEL]"
    fi
    snap jevlocal_settings_downloading; shot_log jevlocal_settings_downloading
    waited=0
    while [ "$waited" -lt 60 ] && \
          [ "$(diag_count "jevlocal: download done")" -le "$DL_DONE_BASE" ]; do
      sleep 2; waited=$((waited + 2))
    done
    DL_START_LINE=$(diag_last "jevlocal: download start shards=11")
    DL_SHARD_LINE=$(diag_last "jevlocal: shard start index=")
    DL_DONE_LINE=$(diag_last "jevlocal: download done")
    log "jevlocal download lines start=[$DL_START_LINE] shard=[$DL_SHARD_LINE] shard_at_cancel=[$DL_SHARD_AT_CANCEL] cancel_tapped=$DL_CANCEL_TAPPED done=[$DL_DONE_LINE]"
    DL_CANCEL_CLASS=$(download_cancel_class "$DL_START_LINE" "$DL_SHARD_AT_CANCEL" "$DL_DONE_LINE")
    log "jevlocal download cancel class=$DL_CANCEL_CLASS"
    case "$DL_CANCEL_CLASS" in
      ok)
        DOWNLOAD_OK=1
        log "jevlocal download start+shard+cancel proven; partial shards kept for resume" ;;
      raced_ready)
        # Fetch completed inside the cancellable window's
        # tail before cancel could take effect. Explicit
        # INCONCLUSIVE race, flag stays 0: READY+delete
        # evidence (delete phase below, full phase later)
        # proves download/delete, never cancel.
        add_inconc "download-cancel-raced-ready" ;;
      network)
        add_inconc "download-network-failed-on-bench-egress" ;;
      *)
        if [ "$DL_CANCEL_TAPPED" != "1" ]; then
          add_inconc "cancel-download-row-not-tappable"
        else
          add_inconc "download-cancel-outcome-not-proven"
        fi ;;
    esac
  elif [ "$(diag_count "jevlocal: download refused reason=no_url")" -ge 1 ]; then
    add_fail "download-no-url-refusal-regression"
  else
    DL_REFUSED_LINE=$(diag_last "jevlocal: download refused reason=")
    log "jevlocal download refused on bench: $DL_REFUSED_LINE (metered dialog may be open; dismissing)"
    dump_ui jevlocal_download_refused
    find_tap "$EV/jevlocal_download_refused.xml" "^Cancel$|^\u53d6\u6d88$" >/dev/null 2>&1 || true
    sleep 1
    add_inconc "download-refused-on-bench-gate-only"
  fi
else
  add_inconc "download-row-not-tappable"
fi

DEL_BASE=$(diag_count "jevlocal: model files deleted")
if tap_settings_row "$DELETE_RE" "Delete local strategist model" model_delete; then
  sleep 2
  dump_ui jevlocal_delete_dialog
  snap jevlocal_delete_dialog; shot_log jevlocal_delete_dialog
  if $UI find-text "$EV/jevlocal_delete_dialog.xml" "Delete the local strategist model\?|\u5220\u9664\u672c\u5730\u519b\u5e08\u6a21\u578b\uff1f" >/dev/null 2>&1; then
    if [ "$DL_STARTED" = "1" ]; then
      # Confirm delete: clears the partial shards so later
      # phases see NOT_DOWNLOADED again.
      if find_tap "$EV/jevlocal_delete_dialog.xml" "^OK$|^\u786e\u5b9a$"; then
        sleep 2
        if [ "$(diag_count "jevlocal: model files deleted=1")" -ge 1 ]; then
          DELETE_DIALOG_OK=1
          log "jevlocal delete confirm removed partial download"
        else
          add_inconc "delete-partial-not-proven"
        fi
      else
        add_inconc "delete-dialog-ok-not-found"
        adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 1
      fi
    elif find_tap "$EV/jevlocal_delete_dialog.xml" "^Cancel$|^\u53d6\u6d88$"; then
      sleep 2
      dump_ui jevlocal_delete_cancelled
      if [ "$(diag_count "jevlocal: model files deleted")" = "$DEL_BASE" ]; then
        DELETE_DIALOG_OK=1
        log "jevlocal delete confirm dialog shown and cancelled, no delete diag"
      else
        add_fail "delete-happened-on-cancel"
      fi
    else
      add_inconc "delete-dialog-cancel-not-found"
      adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 1
    fi
  else
    add_fail "delete-confirm-dialog-missing"
  fi
else
  add_inconc "delete-row-not-tappable"
fi

# ---------- phase 4: self-test flags ----------
SELF_OK=0; ROUTE_OK=0; MONEY_OK=0; DL_OK=0; SHA_OK=0; MODEL_OK=0
SELF_BASE=$(diag_count "jevlocal: selftest")
if tap_settings_row "^JEV local reply self-test$|^JEV \u672c\u5730\u56de\u590d\u81ea\u68c0$" "JEV local reply self-test" jevlocal_selftest; then
  waited=0
  while [ "$waited" -lt 60 ] && [ "$(diag_count "jevlocal: selftest")" -le "$SELF_BASE" ]; do
    sleep 5; waited=$((waited + 5))
  done
  if [ "$(diag_count "jevlocal: selftest")" -gt "$SELF_BASE" ]; then
    SELF_LINE=$(diag_last "jevlocal: selftest")
    log "jevlocal selftest line: $SELF_LINE"
    case "$SELF_LINE" in *"noSilentCloud=1"*"localFirst=1"*"cloudOptIn=1"*"routeNone=1"*) ROUTE_OK=1 ;; esac
    case "$SELF_LINE" in *"moneyNever=1"*"moneyStance=1"*"moneyNormal=1"*) MONEY_OK=1 ;; esac
    case "$SELF_LINE" in *"dlGate=1"*) DL_OK=1 ;; esac
    case "$SELF_LINE" in *"shaRefuse=1"*) SHA_OK=1 ;; esac
    case "$SELF_LINE" in *"modelMissing=1"*) MODEL_OK=1 ;; esac
    if [ "$(selftest_flags_ok "$SELF_LINE")" = "1" ]; then SELF_OK=1
    else add_fail "selftest-flags-not-all-1"; fi
  else
    add_inconc "selftest-diag-not-seen"
  fi
else
  add_inconc "selftest-row-not-tappable"
fi
snap jevlocal_run; shot_log jevlocal_run

# ---------- phase 5: money-stance switch (home plugin category) ----------
# Descriptor rows render inline on the settings home list
# (see header). Phase 4 leaves the VK subpage resumed, so
# classify each dump directly and Back only on a proven VK
# subpage (run #90: lib marker misfired, search scrolled the
# subpage 25 passes). Search toward-top first (home list may
# be left scrolled past the plugin category), then downward,
# with dump-hash stall detection at both ends.
MONEY_SWITCH_OK=0
adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
sleep 3
money_found=0; money_backs=0; money_dir="up"; money_up=0
money_prev_hash=""; money_stalls=0; money_last_text=""
for i in $(seq 1 44); do
  dump_ui "jevlocal_money_$i"
  if $UI find-text "$EV/jevlocal_money_$i.xml" "\u6d89\u94b1\u7acb\u573a" >/dev/null 2>&1; then
    money_found=1
    mstate=$(money_switch_state "jevlocal_money_$i")
    if [ "$mstate" = "unknown" ]; then
      # Row may be half-composed at the viewport edge; one
      # scroll + redump before calling the state unknown.
      scroll_settings_toward_bottom "$CX" "$SH"
      dump_ui "jevlocal_money_${i}b"
      if $UI find-text "$EV/jevlocal_money_${i}b.xml" "\u6d89\u94b1\u7acb\u573a" >/dev/null 2>&1; then
        mstate=$(money_switch_state "jevlocal_money_${i}b")
      fi
    fi
    log "jevlocal money switch found pass $i checked=$mstate"
    snap jevlocal_money_switch; shot_log jevlocal_money_switch
    if [ "$mstate" = "false" ]; then MONEY_SWITCH_OK=1
    elif [ "$mstate" = "true" ]; then add_fail "money-switch-default-on"
    else add_inconc "money-switch-state-unknown"; fi
    break
  fi
  money_last_text=$($UI all-text "$EV/jevlocal_money_$i.xml" 2>/dev/null)
  mkind=$(money_page_kind "$money_last_text")
  if [ "$mkind" = "vk" ] && [ "$money_backs" -lt 4 ]; then
    money_backs=$((money_backs + 1))
    log "jevlocal money nav pass $i: Virtual keyboard subpage (direct kind=vk) - Back to home root ($money_backs/4)"
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1; sleep 2
    money_prev_hash=""; money_stalls=0
    continue
  fi
  if ! grep -q "package=\"$PKG\"" "$EV/jevlocal_money_$i.xml" 2>/dev/null; then
    log "jevlocal money nav pass $i: outside app - relaunching settings"
    adb shell am start --activity-clear-top -n "$PKG/com.osfans.trime.ui.main.MainActivity" >/dev/null 2>&1
    sleep 3; money_prev_hash=""; money_stalls=0
    continue
  fi
  mhash="$(sha256sum "$EV/jevlocal_money_$i.xml" 2>/dev/null | cut -d' ' -f1)"
  if [ -n "$mhash" ] && [ "$mhash" = "$money_prev_hash" ]; then
    money_stalls=$((money_stalls + 1))
  else
    money_stalls=0
  fi
  if [ "$money_dir" = "up" ] && { [ "$money_up" -ge 12 ] || { [ "$money_up" -ge 1 ] && [ "$money_stalls" -ge 2 ]; }; }; then
    money_dir="down"; money_prev_hash=""; money_stalls=0
    log "jevlocal money nav pass $i: home top reached after $money_up toward-top pass(es) - searching downward for plugin category"
  elif [ "$money_dir" = "down" ] && [ "$money_stalls" -ge 3 ]; then
    log "jevlocal money nav pass $i: home bottom reached (dump unchanged x3) - money row absent"
    break
  fi
  money_prev_hash="$mhash"
  if [ "$money_dir" = "up" ]; then
    money_up=$((money_up + 1)); scroll_settings_toward_top "$CX" "$SH"
  else
    scroll_settings_toward_bottom "$CX" "$SH"
  fi
done
if [ "$money_found" != "1" ]; then
  log "jevlocal money switch not found; last visible texts:"
  printf '%s\n' "$money_last_text" | head -12 | while IFS= read -r line; do log "jevlocal money last: $line"; done
  add_inconc "money-switch-not-found-on-home"
fi

# ---------- phase 6: panel default, then degraded ----------
PANEL_DEFAULT_OK=0; PANEL_DEGRADED_OK=0; DEGRADED_ITEMS0_OK=0
run_panel default CLOUD_DEFAULT; rc=$?
if [ "$rc" = "0" ]; then PANEL_DEFAULT_OK=1
elif [ "$rc" = "3" ]; then add_fail "panel-default-route-wrong"
else add_inconc "panel-default-not-reached"; fi

LOCAL_ON_OK=0
if set_switch "$LOCAL_RE" "$LOCAL_NEEDLE" true local_on; then
  [ "$FS_CHECKED_AFTER" = "true" ] && LOCAL_ON_OK=1
fi
if [ "$LOCAL_ON_OK" = "1" ]; then
  ITEMS0_BASE=$(diag_count "draft group=strategist arrived")
  run_panel degraded DEGRADED; rc=$?
  if [ "$rc" = "0" ]; then
    if [ "$(degraded_line_ok "$PANEL_ROUTE_LINE")" = "1" ]; then
      PANEL_DEGRADED_OK=1
    else
      add_fail "panel-degraded-state-not-not-downloaded"
    fi
    last_arrival=$(diag_last "draft group=strategist arrived")
    arrival_now=$(diag_count "draft group=strategist arrived")
    if [ "$arrival_now" -le "$ITEMS0_BASE" ]; then
      # No NEW strategist arrival this round: a stale line
      # (e.g. default panel items=2) must neither pass nor
      # fail degraded items0.
      add_inconc "degraded-arrival-not-seen"
    else
      case "$last_arrival" in
        *"items=0"*) DEGRADED_ITEMS0_OK=1 ;;
        *) add_fail "degraded-strategist-items-not-0" ;;
      esac
    fi
    log "jevlocal degraded arrival: $last_arrival arrivals base=$ITEMS0_BASE now=$arrival_now (zero-cloud anchor: route+items0+shot note/label; no per-group cloud counter in diag)"
  elif [ "$rc" = "3" ]; then
    add_fail "panel-degraded-route-wrong"
  else
    add_inconc "panel-degraded-not-reached"
  fi
else
  add_inconc "local-switch-could-not-enable"
fi
# Restore default state whatever happened above.
set_switch "$LOCAL_RE" "$LOCAL_NEEDLE" false local_restore || \
  log "jevlocal WARNING: local switch restore not confirmed"
log "jevlocal local switch restored after=$FS_CHECKED_AFTER"

# ---------- phase 7: FULL download + LOCAL generation ----------
# Only under check name jevlocalfull (JEVLOCAL_FULL=1).
# Runs last: default phases above already proved start/
# cancel/delete and the degraded panel on NOT_DOWNLOADED,
# so the full fetch cannot disturb their order. The model
# is left READY afterwards (no delete cleanup).
FULL_DL_OK=0; FULL_READY_OK=0; FULL_ROUTE_OK=0; FULL_GEN_OK=0
FULL_WARMUP_OK=0; FULL_INFER_OK=0; FULL_CACHE_RECORD=0
FULL_DIAG_CACHE_OK=0; FULL_PREFIX_OK=0
FULL_DL_FLAG="na"; FULL_READY_FLAG="na"
FULL_ROUTE_FLAG="na"; FULL_GEN_FLAG="na"
FULL_WARMUP_FLAG="na"; FULL_INFER_FLAG="na"
FULL_CACHE_FLAG="na"; FULL_DIAG_CACHE_FLAG="na"
FULL_PREFIX_FLAG="na"
if [ "$FULL_MODE" = "1" ]; then
  log "jevlocalfull: full 986 MB download + LOCAL generation segment starting"
  F_START_BASE=$(diag_count "jevlocal: download start shards=11")
  F_DONE_BASE=$(diag_count "jevlocal: download done")
  F_REFUSED_BASE=$(diag_count "jevlocal: download refused reason=")
  F_VERIFY_BASE=$(diag_count "jevlocal: model verifying")
  F_INSTALL_BASE=$(diag_count "jevlocal: model installed=1")
  F_SHA_BASE=$(diag_count "jevlocal: model sha_mismatch=1")
  F_SHARD_SHA_BASE=$(diag_count "jevlocal: shard sha_mismatch=1")
  F_SHARD_BASE=()
  for si in 0 1 2 3 4 5 6 7 8 9 10; do
    F_SHARD_BASE[$si]=$(diag_count "jevlocal: shard start index=$si ")
  done
  F_STARTED=0
  if tap_settings_row "$DOWNLOAD_RE" "Download local strategist model" model_download_full; then
    wait_download_start jevlocalfull_download "$F_START_BASE" "$F_REFUSED_BASE" 60
    if [ "$(diag_count "jevlocal: download start shards=11")" -gt "$F_START_BASE" ]; then
      F_STARTED=1
      log "jevlocalfull download started: $(diag_last "jevlocal: download start shards=11")"
      waited=0; shot_taken=0
      while [ "$waited" -lt 660 ] && \
            [ "$(diag_count "jevlocal: download done")" -le "$F_DONE_BASE" ]; do
        sleep 10; waited=$((waited + 10))
        if [ "$shot_taken" = "0" ] && [ "$waited" -ge 30 ]; then
          shot_taken=1
          snap jevlocalfull_downloading; shot_log jevlocalfull_downloading
        fi
        if [ $((waited % 60)) = "0" ]; then
          log "jevlocalfull download waiting ${waited}s last_shard=[$(diag_last "jevlocal: shard start index=")]"
        fi
      done
      if [ "$(diag_count "jevlocal: download done")" -le "$F_DONE_BASE" ]; then
        add_inconc "full-download-timeout-660s"
        dump_diag full_download_timeout
      else
        F_START_LINE=$(diag_last "jevlocal: download start shards=11")
        F_DONE_LINE=$(diag_last "jevlocal: download done")
        F_INSTALL_LINE=$(diag_last "jevlocal: model installed=1")
        F_VERIFY_NEW=0
        [ "$(diag_count "jevlocal: model verifying")" -gt "$F_VERIFY_BASE" ] && F_VERIFY_NEW=1
        F_DISTINCT=0
        for si in 0 1 2 3 4 5 6 7 8 9 10; do
          [ "$(diag_count "jevlocal: shard start index=$si ")" -gt "${F_SHARD_BASE[$si]}" ] && \
            F_DISTINCT=$((F_DISTINCT + 1))
        done
        log "jevlocalfull download lines start=[$F_START_LINE] done=[$F_DONE_LINE] installed=[$F_INSTALL_LINE] verifying_new=$F_VERIFY_NEW distinct_shards=$F_DISTINCT waited=${waited}s"
        if [ "$(diag_count "jevlocal: model sha_mismatch=1")" -gt "$F_SHA_BASE" ] || \
           [ "$(diag_count "jevlocal: shard sha_mismatch=1")" -gt "$F_SHARD_SHA_BASE" ]; then
          add_fail "full-download-sha-mismatch"
        fi
        if [ "$(full_download_ok "$F_START_LINE" "$F_DONE_LINE" "$F_INSTALL_LINE" "$F_DISTINCT" "$F_VERIFY_NEW")" = "1" ]; then
          FULL_DL_OK=1
          log "jevlocalfull full download+assembly+whole-file sha+install proven"
        else
          case "$(download_done_class "$F_DONE_LINE")" in
            fail) add_fail "full-download-checksum" ;;
            ok) add_fail "full-download-anchors-incomplete" ;;
            *) add_inconc "full-download-not-completed" ;;
          esac
        fi
      fi
    elif [ "$(diag_count "jevlocal: download refused reason=no_url")" -gt "$F_REFUSED_BASE" ]; then
      add_fail "full-download-no-url-refusal-regression"
    else
      log "jevlocalfull download refused on bench: $(diag_last "jevlocal: download refused reason=")"
      dump_ui jevlocalfull_download_refused
      find_tap "$EV/jevlocalfull_download_refused.xml" "^Cancel$|^\u53d6\u6d88$" >/dev/null 2>&1 || true
      sleep 1
      add_inconc "full-download-refused-on-bench"
    fi
  else
    add_inconc "full-download-row-not-tappable"
  fi
  FULL_DL_FLAG="$FULL_DL_OK"

  if [ "$FULL_DL_OK" = "1" ]; then
    # Settings status must now read Ready + 986 MB.
    for i in 1 2 3 4; do scroll_settings_toward_top "$CX" "$SH"; done
    collect_union modelfull 14 "986 MB"
    UNION_FULL=$(cat "$EV/jevlocal_union_modelfull.txt" 2>/dev/null)
    if [ "$(status_ready_ok "$UNION_FULL")" = "1" ]; then
      FULL_READY_OK=1
    else
      add_inconc "full-status-ready-not-proven"
    fi
    snap jevlocalfull_settings_ready; shot_log jevlocalfull_settings_ready
  fi
  FULL_READY_FLAG="$FULL_READY_OK"

  if [ "$FULL_DL_OK" = "1" ]; then
    LOCAL_ON_FULL_OK=0
    if set_switch "$LOCAL_RE" "$LOCAL_NEEDLE" true local_on_full; then
      [ "$FS_CHECKED_AFTER" = "true" ] && LOCAL_ON_FULL_OK=1
    fi
    if [ "$LOCAL_ON_FULL_OK" = "1" ]; then
      F_ARRIVAL_BASE=$(diag_count "draft group=strategist arrived")
      F_LOCAL_DONE_BASE=$(diag_count "strategist local done")
      F_LOCAL_FAILED_BASE=$(diag_count "strategist local failed")
      F_WARMUP_BASE=$(diag_count "$WARMUP_NEEDLE")
      F_STAGE_DONE_BASE=$(diag_count "jevlocal: strategist stage=done")
      F_STAGE_FAILED_BASE=$(diag_count "jevlocal: strategist stage=failed")
      F_FT_TIMEOUT_BASE=$(diag_count "jevlocal: strategist stage=timeout tier=first_token")
      F_INFER_START_BASE=$(diag_count "jevlocal: strategist stage=infer-start")
      F_PREFIX_BASE=$(diag_count "jevlocal: strategist stage=prefix")
      run_panel local LOCAL; rc=$?
      if [ "$rc" = "0" ]; then
        case "$PANEL_ROUTE_LINE" in
          *"strategist route=LOCAL state=READY swap="*) FULL_ROUTE_OK=1 ;;
          *) add_fail "full-route-local-state-not-ready" ;;
        esac
        log "jevlocalfull route line: $PANEL_ROUTE_LINE"
        waited=0
        while [ "$waited" -lt 240 ] && \
              [ "$(diag_count "strategist local done")" -le "$F_LOCAL_DONE_BASE" ] && \
              [ "$(diag_count "strategist local failed")" -le "$F_LOCAL_FAILED_BASE" ]; do
          sleep 5; waited=$((waited + 5))
        done
        snap jevlocalfull_panel_local_settled
        shot_log jevlocalfull_panel_local_settled
        if [ "$(diag_count "strategist local done")" -gt "$F_LOCAL_DONE_BASE" ]; then
          F_LOCAL_LINE=$(diag_last "strategist local done")
          log "jevlocalfull local done line: $F_LOCAL_LINE waited=${waited}s"
          case "$(local_done_class "$F_LOCAL_LINE")" in
            ok)
              # Arrival must be a NEW strategist group items>=1.
              waited=0
              while [ "$waited" -lt 30 ] && \
                    [ "$(diag_count "draft group=strategist arrived")" -le "$F_ARRIVAL_BASE" ]; do
                sleep 2; waited=$((waited + 2))
              done
              F_ARRIVAL_LINE=$(diag_last "draft group=strategist arrived")
              log "jevlocalfull strategist arrival: $F_ARRIVAL_LINE"
              if [ "$(diag_count "draft group=strategist arrived")" -gt "$F_ARRIVAL_BASE" ] && \
                 [ "$(arrival_items_ok "$F_ARRIVAL_LINE")" = "1" ]; then
                FULL_GEN_OK=1
                log "jevlocalfull LOCAL true generation proven (items>=1 fallback=0, local-source header on panel shots for adjudicator)"
              else
                add_inconc "full-local-arrival-not-proven"
              fi
              ;;
            fallback) add_inconc "full-local-fallback-only" ;;
            empty) add_inconc "full-local-empty" ;;
            *) add_fail "full-local-done-malformed" ;;
          esac
        elif [ "$(diag_count "strategist local failed")" -gt "$F_LOCAL_FAILED_BASE" ]; then
          F_LOCAL_LINE=$(diag_last "strategist local failed")
          log "jevlocalfull local failed line: $F_LOCAL_LINE waited=${waited}s"
          if [ "$(local_failed_class "$F_LOCAL_LINE")" = "fail" ]; then
            add_fail "full-local-generation-failed"
          else
            add_inconc "full-local-generation-failed-bench"
          fi
        else
          add_inconc "full-local-done-timeout-240s"
          dump_diag full_local_timeout
        fi
        # spike151 warmup diag: plugin init after the
        # force-stop in open_fixture warm-ups when the local
        # switch is on and the model is READY. No new line =
        # not reached (INCONCLUSIVE); ok=1 without the
        # warmupPrefillMs anchor = diag regression (FAIL,
        # sentinel proves the 3.32.151 package).
        if [ "$(diag_count "$WARMUP_NEEDLE")" -gt "$F_WARMUP_BASE" ]; then
          F_WARMUP_LINE=$(diag_last "$WARMUP_NEEDLE")
          log "jevlocalfull warmup line: $F_WARMUP_LINE"
          if [ "$(warmup_diag_ok "$F_WARMUP_LINE")" = "1" ]; then
            FULL_WARMUP_OK=1
          else
            case "$F_WARMUP_LINE" in
              *" ok=1 "*) add_fail "full-warmup-diag-anchor-missing" ;;
              *) add_inconc "full-warmup-not-ok" ;;
            esac
          fi
        else
          add_inconc "full-warmup-not-reached"
        fi
        # spike151 infer diag anchors. The process stage
        # line can lag the panel local-failed line (first-
        # token timeout cancels native prefill, run #95
        # infer ran 40.7s), so wait bounded for it.
        waited=0
        while [ "$waited" -lt 60 ] && \
              [ "$(diag_count "jevlocal: strategist stage=done")" -le "$F_STAGE_DONE_BASE" ] && \
              [ "$(diag_count "jevlocal: strategist stage=failed")" -le "$F_STAGE_FAILED_BASE" ]; do
          sleep 5; waited=$((waited + 5))
        done
        F_STAGE_LINE=""; F_STAGE_KIND=""
        if [ "$(diag_count "jevlocal: strategist stage=done")" -gt "$F_STAGE_DONE_BASE" ]; then
          F_STAGE_KIND="done"
          F_STAGE_LINE=$(diag_last "jevlocal: strategist stage=done")
        elif [ "$(diag_count "jevlocal: strategist stage=failed")" -gt "$F_STAGE_FAILED_BASE" ]; then
          F_STAGE_KIND="failed"
          F_STAGE_LINE=$(diag_last "jevlocal: strategist stage=failed")
        fi
        F_FT_TIMEOUT_NEW=0
        [ "$(diag_count "jevlocal: strategist stage=timeout tier=first_token")" -gt "$F_FT_TIMEOUT_BASE" ] && F_FT_TIMEOUT_NEW=1
        log "jevlocalfull infer stage kind=${F_STAGE_KIND:-none} first_token_timeout_new=$F_FT_TIMEOUT_NEW line=[$F_STAGE_LINE]"
        F_ACTUAL1=""
        if [ "$F_STAGE_KIND" = "done" ]; then
          if [ "$(infer_stats_ok "$F_STAGE_LINE")" = "1" ]; then
            FULL_INFER_OK=1
            F_ACTUAL1=$(infer_field "$F_STAGE_LINE" prefillTokensActual)
            F_RATE_CLASS=$(infer_rate_class "$F_STAGE_LINE")
            log "jevlocalfull infer diag prefillTokS=$(infer_field "$F_STAGE_LINE" prefillTokS) ttftMs=$(infer_field "$F_STAGE_LINE" ttftMs) decodeTokS=$(infer_field "$F_STAGE_LINE" decodeTokS) prefixCachedTokens=$(infer_field "$F_STAGE_LINE" prefixCachedTokens) prefillTokensActual=$F_ACTUAL1 threadsUsed=$(printf '%s' "$F_STAGE_LINE" | sed -n 's/.*threadsUsed=\([0-9]*\/[0-9]*\).*/\1/p') rate_class=$F_RATE_CLASS (bench functional tier prefillTokS>=10 on >=100-token prefill; product first-token tier stays 30s)"
            if [ "$F_RATE_CLASS" = "slow" ]; then
              # Generation finished but under the consult
              # rate floor: bench-slow attribution, not a
              # product FAIL and not a fake PASS.
              add_inconc "full-prefill-rate-below-floor-bench"
            fi
          else
            # stage=done always appends formatInferStats in
            # spike151 source; absence on the sentinel-
            # proven package is a diag regression.
            add_fail "full-infer-diag-anchors-missing"
          fi
        elif [ "$F_STAGE_KIND" = "failed" ]; then
          if [ "$(infer_stats_ok "$F_STAGE_LINE")" = "1" ]; then
            FULL_INFER_OK=1
            F_ACTUAL1=$(infer_field "$F_STAGE_LINE" prefillTokensActual)
            log "jevlocalfull infer diag (failed) prefillTokS=$(infer_field "$F_STAGE_LINE" prefillTokS) ttftMs=$(infer_field "$F_STAGE_LINE" ttftMs) prefixCachedTokens=$(infer_field "$F_STAGE_LINE" prefixCachedTokens) prefillTokensActual=$F_ACTUAL1 threadsUsed=$(printf '%s' "$F_STAGE_LINE" | sed -n 's/.*threadsUsed=\([0-9]*\/[0-9]*\).*/\1/p') rate_class=$(infer_rate_class "$F_STAGE_LINE") first_token_timeout_new=$F_FT_TIMEOUT_NEW (rate/threads attribute bench-slow vs product; generation verdict already recorded above)"
          else
            # Early fail paths log stats=null legitimately.
            add_inconc "full-infer-diag-not-reached"
          fi
        elif [ "$(diag_count "strategist local done")" -gt "$F_LOCAL_DONE_BASE" ]; then
          add_fail "full-infer-diag-anchors-missing"
        else
          add_inconc "full-infer-diag-not-reached"
        fi
        # spike153 first-request prefill cost: judge the
        # first real request's cached/real/actual anchors
        # plus the prefix line, whatever the generation
        # outcome was (a timeout with anchors met still
        # proves slimming+prefix; anchors violated is a
        # product FAIL even if generation also timed out).
        F_PREFIX_LINE=""; F_INFER_START_LINE=""
        [ "$(diag_count "jevlocal: strategist stage=prefix")" -gt "$F_PREFIX_BASE" ] && \
          F_PREFIX_LINE=$(diag_last "jevlocal: strategist stage=prefix")
        [ "$(diag_count "jevlocal: strategist stage=infer-start")" -gt "$F_INFER_START_BASE" ] && \
          F_INFER_START_LINE=$(diag_last "jevlocal: strategist stage=infer-start")
        F_FIRST_CLASS=$(first_request_class \
          "$(infer_field "$F_STAGE_LINE" prefixCachedTokens)" \
          "$(infer_field "$F_INFER_START_LINE" realTokens)" \
          "$(infer_field "$F_STAGE_LINE" prefillTokensActual)" \
          "$(infer_field "$F_PREFIX_LINE" warmupPrefixTokens)")
        log "jevlocalfull first-request prefix class=$F_FIRST_CLASS cached=$(infer_field "$F_STAGE_LINE" prefixCachedTokens) realTokens=$(infer_field "$F_INFER_START_LINE" realTokens) actual=$(infer_field "$F_STAGE_LINE" prefillTokensActual) warmupPrefixTokens=$(infer_field "$F_PREFIX_LINE" warmupPrefixTokens) prefix_line=[$F_PREFIX_LINE]"
        case "$F_FIRST_CLASS" in
          ok) FULL_PREFIX_OK=1 ;;
          fail) add_fail "full-first-request-prefix-mismatch" ;;
          *) add_inconc "full-first-request-prefix-not-proven" ;;
        esac
        # spike151 KV prefix cache second request, demoted
        # spike152 (D) to record-only: the PASS gate is the
        # diag three-run below (full_diag_cache). This
        # segment still attempts when the first generation
        # succeeded and logs its class, but never add_fail /
        # add_inconc and never gates the verdict.
        # Second same-fixture
        # request WITHOUT force-stop (run_panel would kill
        # the :strategist process and cold-clear KV; swap
        # button has no bench tap precedent). Close panel
        # with BACK, recover keyboard, re-tap AI toolbar.
        # Any trigger failure = INCONCLUSIVE, never a
        # whole-segment fake FAIL. Output equivalence is
        # NOT judged here (candidate text is not in diag,
        # IME window has no nodes): only cached>0 plus
        # shrunken actual prefill.
        if [ "$FULL_GEN_OK" = "1" ] && [ "$FULL_INFER_OK" = "1" ]; then
          F2_ROUTE_BASE=$(diag_count "strategist route=")
          F2_LOCAL_DONE_BASE=$(diag_count "strategist local done")
          F2_LOCAL_FAILED_BASE=$(diag_count "strategist local failed")
          F2_STAGE_DONE_BASE=$(diag_count "jevlocal: strategist stage=done")
          adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
          sleep 3
          snap jevlocalfull_panel_closed; shot_log jevlocalfull_panel_closed
          kb=0
          for i in 1 2 3 4 5; do
            snap "jevlocalfull_kbprobe_cache_$i"
            if kb_visible_shot "jevlocalfull_kbprobe_cache_$i"; then kb=1; break; fi
            focus_fixture_input "cache_$i"
          done
          if [ "$kb" != "1" ]; then
            log "jevlocalfull cache record-only: keyboard not recovered"
          else
            consent_pregrant "jevlocalfull_cache"
            tap_toolbar_pm "$SW" "$SH" 750 "jevlocalfull AI toolbar cache" "jevlocalfull_cache_toolbar_probe" || \
              log "jevlocalfull cache toolbar tap unverified - waiting for route diag anyway"
            waited=0
            while [ "$waited" -lt 90 ] && \
                  [ "$(diag_count "strategist route=")" -le "$F2_ROUTE_BASE" ]; do
              dump_ui "jevlocalfull_cache_consent"
              if find_tap "$EV/jevlocalfull_cache_consent.xml" "^Start now$|^\u5f00\u59cb$"; then
                log "jevlocalfull cache consent approved at ${waited}s"
              fi
              sleep 5; waited=$((waited + 5))
            done
            F2_ROUTE_LINE=""
            [ "$(diag_count "strategist route=")" -gt "$F2_ROUTE_BASE" ] && \
              F2_ROUTE_LINE=$(diag_last "strategist route=")
            log "jevlocalfull cache second route line: [$F2_ROUTE_LINE] waited=${waited}s"
            case "$F2_ROUTE_LINE" in
              *"strategist route=LOCAL state=READY swap="*)
                waited=0
                while [ "$waited" -lt 240 ] && \
                      [ "$(diag_count "strategist local done")" -le "$F2_LOCAL_DONE_BASE" ] && \
                      [ "$(diag_count "strategist local failed")" -le "$F2_LOCAL_FAILED_BASE" ]; do
                  sleep 5; waited=$((waited + 5))
                done
                snap jevlocalfull_panel_cache_settled
                shot_log jevlocalfull_panel_cache_settled
                if [ "$(diag_count "strategist local done")" -gt "$F2_LOCAL_DONE_BASE" ]; then
                  F2_LOCAL_LINE=$(diag_last "strategist local done")
                  waited=0
                  while [ "$waited" -lt 60 ] && \
                        [ "$(diag_count "jevlocal: strategist stage=done")" -le "$F2_STAGE_DONE_BASE" ]; do
                    sleep 5; waited=$((waited + 5))
                  done
                  if [ "$(diag_count "jevlocal: strategist stage=done")" -gt "$F2_STAGE_DONE_BASE" ]; then
                    F2_STAGE_LINE=$(diag_last "jevlocal: strategist stage=done")
                    log "jevlocalfull cache second local done: $F2_LOCAL_LINE class=$(local_done_class "$F2_LOCAL_LINE")"
                    log "jevlocalfull cache second stage line: $F2_STAGE_LINE"
                    if [ "$(infer_stats_ok "$F2_STAGE_LINE")" != "1" ]; then
                      add_fail "full-infer-diag-anchors-missing"
                    else
                      F2_CACHED=$(infer_field "$F2_STAGE_LINE" prefixCachedTokens)
                      F2_ACTUAL=$(infer_field "$F2_STAGE_LINE" prefillTokensActual)
                      F2_LOADMS=$(infer_field "$F2_STAGE_LINE" loadMs)
                      F2_CACHE_CLASS=$(cache_class "$F2_CACHED" "$F2_ACTUAL" "$F_ACTUAL1" "$F2_LOADMS")
                      log "jevlocalfull cache judged cached2=$F2_CACHED actual2=$F2_ACTUAL actual1=$F_ACTUAL1 loadMs2=$F2_LOADMS class=$F2_CACHE_CLASS (true output equivalence NOT closed on bench: candidate text not in diag, IME window has no nodes; settled shot is eyeball-only)"
                      case "$F2_CACHE_CLASS" in
                        ok) FULL_CACHE_RECORD=1 ;;
                        *) FULL_CACHE_RECORD=0 ;;
                      esac
                      log "jevlocalfull cache record-only class=$F2_CACHE_CLASS full_cache_record=$FULL_CACHE_RECORD (PASS gate is full_diag_cache)"
                    fi
                  else
                    log "jevlocalfull cache record-only: second stage not seen"
                  fi
                elif [ "$(diag_count "strategist local failed")" -gt "$F2_LOCAL_FAILED_BASE" ]; then
                  log "jevlocalfull cache second local failed: $(diag_last "strategist local failed")"
                  log "jevlocalfull cache record-only: second generation failed"
                else
                  log "jevlocalfull cache record-only: second timeout 240s"
                  dump_diag full_cache_timeout
                fi
                ;;
              *) log "jevlocalfull cache record-only: second not reached" ;;
            esac
          fi
        else
          log "jevlocalfull cache segment not attempted (first generation/diag not proven gen=$FULL_GEN_OK infer_diag=$FULL_INFER_OK)"
          log "jevlocalfull cache_verified=false reason=first-generation-not-proven gate=full_diag_cache"
        fi
      elif [ "$rc" = "3" ]; then
        add_fail "full-panel-route-not-local"
        log "jevlocalfull wrong route line: $PANEL_ROUTE_LINE"
      else
        add_inconc "full-panel-local-not-reached"
      fi
    else
      add_inconc "full-local-switch-could-not-enable"
    fi
    set_switch "$LOCAL_RE" "$LOCAL_NEEDLE" false local_restore_full || \
      log "jevlocalfull WARNING: local switch restore not confirmed"
    log "jevlocalfull local switch restored after=$FS_CHECKED_AFTER model left READY"
    # spike152 (E): diag three-run cache probe, last in
    # the full segment so its reset cannot disturb the
    # warmup/infer anchors above. Tap the settings row,
    # wait for a NEW diag-cache-done line (120s), judge
    # the three run lines with diag_cache_class. Row not
    # tappable / timeout / unparsed = INCONCLUSIVE, never
    # a fake PASS; parsed-but-wrong numbers = FAIL.
    DIAG_DONE_BASE=$(diag_count "stage=diag-cache-done")
    if tap_settings_row "^JEV local strategist cache self-test$|^JEV \u672c\u5730\u519b\u5e08\u7f13\u5b58\u81ea\u68c0$" "JEV local strategist cache self-test" jevlocal_diag_cache; then
      waited=0
      while [ "$waited" -lt 120 ] && \
            [ "$(diag_count "stage=diag-cache-done")" -le "$DIAG_DONE_BASE" ]; do
        sleep 5; waited=$((waited + 5))
      done
      snap jevlocalfull_diag_cache_settled
      shot_log jevlocalfull_diag_cache_settled
      if [ "$(diag_count "stage=diag-cache-done")" -gt "$DIAG_DONE_BASE" ]; then
        D_DONE_LINE=$(diag_last "stage=diag-cache-done")
        D_RUN1=$(diag_last "stage=diag-cache run=1 ")
        D_RUN2=$(diag_last "stage=diag-cache run=2 ")
        D_RUN3=$(diag_last "stage=diag-cache run=3 ")
        log "jevlocalfull diag-cache done waited=${waited}s line=[$D_DONE_LINE]"
        log "jevlocalfull diag-cache run1=[$D_RUN1]"
        log "jevlocalfull diag-cache run2=[$D_RUN2]"
        log "jevlocalfull diag-cache run3=[$D_RUN3]"
        D_HASH1=$(printf '%s' "$D_RUN1" | sed -n 's/.*outHash=\([0-9a-f]*\).*/\1/p')
        D_HASH2=$(printf '%s' "$D_RUN2" | sed -n 's/.*outHash=\([0-9a-f]*\).*/\1/p')
        D_HASHEQ=0
        if [ -n "$D_HASH1" ] && [ "$D_HASH1" = "$D_HASH2" ]; then
          D_HASHEQ=1
        fi
        D_CLASS=$(diag_cache_class \
          "$(infer_field "$D_RUN1" cached)" \
          "$(infer_field "$D_RUN1" actual)" \
          "$(infer_field "$D_RUN1" promptTokens)" \
          "$(infer_field "$D_RUN2" cached)" \
          "$(infer_field "$D_RUN2" actual)" \
          "$D_HASHEQ" \
          "$(infer_field "$D_RUN3" cached)" \
          "$(infer_field "$D_RUN3" promptTokens)")
        log "jevlocalfull diag-cache judged class=$D_CLASS hashEq=$D_HASHEQ"
        case "$D_DONE_LINE" in
          *"ok=1"*)
            case "$D_CLASS" in
              ok) FULL_DIAG_CACHE_OK=1 ;;
              fail) add_fail "full-diag-cache-mismatch" ;;
              *) add_inconc "full-diag-cache-not-proven" ;;
            esac
            ;;
          *) add_inconc "full-diag-cache-not-proven" ;;
        esac
      else
        add_inconc "full-diag-cache-not-proven"
        dump_diag full_diag_cache_timeout
      fi
    else
      add_inconc "full-diag-cache-not-proven"
    fi
  fi
  FULL_ROUTE_FLAG="$FULL_ROUTE_OK"
  FULL_GEN_FLAG="$FULL_GEN_OK"
  FULL_WARMUP_FLAG="$FULL_WARMUP_OK"
  FULL_INFER_FLAG="$FULL_INFER_OK"
  FULL_CACHE_FLAG="$FULL_CACHE_RECORD"
  FULL_DIAG_CACHE_FLAG="$FULL_DIAG_CACHE_OK"
  FULL_PREFIX_FLAG="$FULL_PREFIX_OK"
fi

# ---------- phase 8: privacy + sentinel + verdict ----------
PRIVACY_OK=1
DIAG_LINES=$(adb shell cat "$STATUS_FILE" 2>/dev/null | tr -d '\r' | grep -E "jevlocal:|strategist" || true)
leak=$(privacy_leak_in "$DIAG_LINES")
if [ -n "$leak" ]; then
  PRIVACY_OK=0
  add_fail "privacy-canary-in-diag"
  log "jevlocal privacy leak needle present in jevlocal/strategist diag"
fi
SENTINEL_OK=0
[ "$(diag_count "logging enabled version=$EXPECT_VERSION")" -ge 1 ] && SENTINEL_OK=1
[ "$SENTINEL_OK" = "1" ] || add_inconc "sentinel-version-not-seen"
dump_diag final
LOCAL_GEN_FLAG="not_covered"
[ "$FULL_MODE" = "1" ] && LOCAL_GEN_FLAG="$FULL_GEN_OK"
log "JEVLOCAL_FLAGS sentinel=$SENTINEL_OK kb=$KB_OK default_off=$DEFAULT_OFF_OK fallback_off=$FALLBACK_OFF_OK settings_rows=$SETTINGS_ROWS_OK status_notdl=$STATUS_OK download_start_cancel=$DOWNLOAD_OK delete_dialog=$DELETE_DIALOG_OK money_switch=$MONEY_SWITCH_OK selftest=$SELF_OK route=$ROUTE_OK money=$MONEY_OK dl_gate=$DL_OK sha_refuse=$SHA_OK model_missing=$MODEL_OK panel_default=$PANEL_DEFAULT_OK panel_degraded=$PANEL_DEGRADED_OK degraded_items0=$DEGRADED_ITEMS0_OK privacy=$PRIVACY_OK full_download=$FULL_DL_FLAG full_ready=$FULL_READY_FLAG full_route_local=$FULL_ROUTE_FLAG full_local_gen=$FULL_GEN_FLAG full_warmup_diag=$FULL_WARMUP_FLAG full_infer_diag=$FULL_INFER_FLAG full_cache_record=$FULL_CACHE_FLAG full_diag_cache=$FULL_DIAG_CACHE_FLAG full_prefix=$FULL_PREFIX_FLAG local_gen=$LOCAL_GEN_FLAG"
log "JEVLOCAL_REASONS fail=[$FAIL_REASONS] inconclusive=[$INCONC_REASONS]"
VERDICT_DONE=1
FULL_PASS_OK=1
if [ "$FULL_MODE" = "1" ]; then
  FULL_PASS_OK=0
  if [ "$FULL_DL_OK" = "1" ] && [ "$FULL_READY_OK" = "1" ] && \
     [ "$FULL_ROUTE_OK" = "1" ] && [ "$FULL_GEN_OK" = "1" ] && \
     [ "$FULL_WARMUP_OK" = "1" ] && [ "$FULL_INFER_OK" = "1" ] && \
     [ "$FULL_DIAG_CACHE_OK" = "1" ] && \
     [ "$FULL_PREFIX_OK" = "1" ]; then
    FULL_PASS_OK=1
  fi
fi
if [ -n "$FAIL_REASONS" ]; then
  log "VERDICT $CHECK_NAME: FAIL (anchors contradicted:$FAIL_REASONS; see JEVLOCAL_FLAGS and shots)"
elif [ "$SENTINEL_OK" = "1" ] && [ "$KB_OK" = "1" ] && \
   [ "$DEFAULT_OFF_OK" = "1" ] && [ "$FALLBACK_OFF_OK" = "1" ] && \
   [ "$SETTINGS_ROWS_OK" = "1" ] && [ "$STATUS_OK" = "1" ] && \
   [ "$DOWNLOAD_OK" = "1" ] && [ "$DELETE_DIALOG_OK" = "1" ] && \
   [ "$MONEY_SWITCH_OK" = "1" ] && [ "$SELF_OK" = "1" ] && \
   [ "$PANEL_DEFAULT_OK" = "1" ] && [ "$PANEL_DEGRADED_OK" = "1" ] && \
   [ "$DEGRADED_ITEMS0_OK" = "1" ] && [ "$PRIVACY_OK" = "1" ] && \
   [ "$FULL_PASS_OK" = "1" ]; then
  if [ "$FULL_MODE" = "1" ]; then
    log "VERDICT $CHECK_NAME: PASS (default+degraded criteria plus full 986 MB shard download/assembly/whole-file sha/install READY, route=LOCAL true generation items>=1 fallback=0, spike151 warmup/infer diag anchors with prefill rate tier, and KV prefix-cache proven by diag three-run (cold/hot/negative-control, greedy hash equal); real-fixture second request record-only cache_verified as logged; adjudicator eyeballs panel shots for local-source header label and settings Ready shot; x86 twin timing does not prove arm64 device)"
  else
    log "VERDICT $CHECK_NAME: PASS (default cloud route, degraded note route+items0, settings rows/download start+cancel/delete dialog, money switch off, selftest flags, privacy canary clean; adjudicator eyeballs panel/settings shots for verbatim note and header labels; full 986 MB download/install + LOCAL true generation NOT covered, run jevlocalfull)"
  fi
else
  log "VERDICT $CHECK_NAME: INCONCLUSIVE (bench/cloud did not reach every anchor:$INCONC_REASONS; no product anchor contradicted; see JEVLOCAL_FLAGS and shots)"
fi
