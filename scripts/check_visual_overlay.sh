#!/usr/bin/env bash
# Split visual gate (run #54: single 840s visual timed out
# with 8/13 shots). Part overlay; see check_visual.sh.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VISUAL_PART=overlay exec bash "$ROOT/scripts/check_visual.sh"
