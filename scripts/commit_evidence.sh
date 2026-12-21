#!/usr/bin/env bash
# Commit evidence/ to the `results` branch under runs/<run_id>/ so the
# verdict and text evidence can be read back through the GitHub API
# (the workflow artifact carries the same files for human download).
set -u
EV_DIR="${GITHUB_WORKSPACE:-$PWD}/evidence"
[ -d "$EV_DIR" ] || { echo "no evidence dir, nothing to commit"; exit 0; }
TMP="$(mktemp -d)"
cd "$TMP"
git init -q
git config user.email "ci-bench@localhost"
git config user.name "lingxi-ci-bench"
git remote add origin "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"
if git ls-remote --exit-code --heads origin results >/dev/null 2>&1; then
  git fetch -q --depth 1 origin results
  git checkout -q -b results FETCH_HEAD
else
  git checkout -q --orphan results
fi
DEST="runs/${GITHUB_RUN_ID:-local}"
mkdir -p "$DEST"
cp -r "$EV_DIR"/. "$DEST"/
git add -A
if git diff --cached --quiet; then
  echo "no evidence changes to commit"
  exit 0
fi
git commit -q -m "evidence: run ${GITHUB_RUN_ID:-local} (${GITHUB_WORKFLOW:-ime-verify})"
git push -q origin results
echo "evidence pushed to results branch: $DEST"
