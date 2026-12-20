#!/usr/bin/env bash
# refuse-git-merge.sh
# Refuses any git merge invocation outright.
# Silent on allow. Writes a one-line refusal to stdout and exits 2 on deny.
#
# Hook event: PreToolUse
# Matcher: Bash
#
# Squash merges must be performed via: gh pr merge --squash

set -euo pipefail

# Read the PreToolUse JSON payload from stdin
payload="$(cat)"

# Extract tool_input.command; empty string if absent
command="$(printf '%s' "$payload" | jq -r '.tool_input.command // empty')"

# Match `git merge` as a whole token: not git merge-base, git merge-tree, etc.
# Regex: preceded by start-of-string or whitespace/semicolon/pipe/ampersand,
#        then `git` whitespace `merge`, then end-of-string or whitespace.
if ! printf '%s' "$command" | grep -qE '(^|[[:space:];&|])git[[:space:]]+merge([[:space:]]|$)'; then
    exit 0
fi

echo "git merge is disabled in this plugin: use the squash-merge convention (gh pr merge --squash) instead."
exit 2
