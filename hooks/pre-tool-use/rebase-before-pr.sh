#!/usr/bin/env bash
# rebase-before-pr.sh
# Blocks gh pr create when the current branch is behind origin/main.
# Silent on allow. Writes a recovery recipe to stderr and exits 2 on deny.
#
# Hook event: PreToolUse
# Matcher: Bash

set -euo pipefail

# Read the PreToolUse JSON payload from stdin
payload="$(cat)"

# Extract tool_input.command; empty string if absent
command="$(printf '%s' "$payload" | jq -r '.tool_input.command // empty' 2>/dev/null || true)"

# If jq is absent or field is missing, allow silently
if [[ -z "$command" ]]; then
    exit 0
fi

# Only gate on gh pr create invocations
if ! printf '%s' "$command" | grep -qE '^gh[[:space:]]+pr[[:space:]]+create\b'; then
    exit 0
fi

# Fetch latest origin/main so local tracking ref is up to date
git fetch origin main --quiet 2>/dev/null || true

# Count commits on origin/main that are not on HEAD
behind="$(git rev-list HEAD..origin/main --count 2>/dev/null || echo 0)"

if [[ "$behind" -gt 0 ]]; then
    echo "Refused: branch is ${behind} commit(s) behind origin/main. Rebase before opening a PR:" >&2
    echo "  git fetch origin main" >&2
    echo "  git rebase origin/main" >&2
    echo "  git push --force-with-lease" >&2
    exit 2
fi

exit 0
