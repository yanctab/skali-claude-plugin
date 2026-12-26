#!/usr/bin/env bash
# refuse-non-squash-pr-merge.sh
# Refuses any `gh pr merge` invocation that does not include --squash.
# Silent on allow. Writes the reason to stderr, which is what Claude is
# shown, and exits 2 on deny.
#
# Hook event: PreToolUse
# Matcher: Bash
#
# All PRs must be merged with: gh pr merge --squash

set -euo pipefail

# Read the PreToolUse JSON payload from stdin
payload="$(cat)"

# Extract tool_input.command; empty string if absent
command="$(printf '%s' "$payload" | jq -r '.tool_input.command // empty')"

# If the command does not contain `gh pr merge`, pass through silently
if ! printf '%s' "$command" | grep -qE '(^|[[:space:]])gh[[:space:]]+pr[[:space:]]+merge([[:space:]]|$)'; then
    exit 0
fi

# Check whether --squash appears as a standalone argument (not --squash-commit or similar)
if printf '%s' "$command" | grep -qE '(^|[[:space:]])--squash([[:space:]]|$)'; then
    exit 0
fi

echo "Refusing: this repo requires squash merges. Re-run with 'gh pr merge --squash' (optionally with --delete-branch)." >&2
exit 2
