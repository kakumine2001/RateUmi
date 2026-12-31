#!/usr/bin/env bash
set -euo pipefail

# Keep required jobs visible on every PR. Only a confirmed empty diff skips work.
run=true
if [[ ${GITHUB_EVENT_NAME:?} == pull_request ]]; then
  # The PR checkout is GitHub's test merge. Fetching depth 2 includes its base.
  if git diff --no-renames --quiet "${PR_BASE:?}" HEAD -- .gitattributes 'scripts/check-*' "$@"; then
    run=false
    echo "No relevant changes. Skipping compilation and tests." >> "$GITHUB_STEP_SUMMARY"
  else
    status=$?
    [[ $status == 1 ]] || exit "$status"
  fi
fi
echo "run=$run" >> "$GITHUB_OUTPUT"
