#!/usr/bin/env bash
# refuse-commit-on-main.sh
# Refuses git commit when the current branch is main or master.
# Silent on allow. Writes a one-line refusal to stderr and exits 2 on deny.
#
# Hook event: PreToolUse
# Matcher: Bash

set -euo pipefail

# Read the PreToolUse JSON payload from stdin
payload="$(cat)"

# Extract tool_input.command; empty string if absent
command="$(printf '%s' "$payload" | jq -r '.tool_input.command // ""')"

# Only gate on git commit invocations
if ! printf '%s' "$command" | grep -qE '^(env[[:space:]]+[^=]+=\S+[[:space:]]+)*git(\s+-C\s+\S+)?\s+commit(\s|$)'; then
    exit 0
fi

# Not inside a git work tree — allow
if ! git rev-parse --is-inside-work-tree > /dev/null 2>&1; then
    exit 0
fi

branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"

if [[ "$branch" == "main" || "$branch" == "master" ]]; then
    echo "Refused: cannot commit directly to '$branch'. Create a feature branch first:" >&2
    echo "  git checkout -b <your-slice-branch>" >&2
    exit 2
fi

exit 0
