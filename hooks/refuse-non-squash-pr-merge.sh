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

[[ "$command" == *merge* ]] || exit 0

# shellcheck source=lib/command-code.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/command-code.sh"

# --squash as a word of its own (not --squash-commit or similar)
squash='(^|[[:space:]])--squash([[:space:]<>}]|$)'

# each `gh pr merge` that the shell runs needs --squash among its own words
while IFS= read -r run; do
    [[ -n "$run" ]] || continue
    if [[ ! "$run" =~ $squash ]]; then
        echo "Refusing: this repo requires squash merges. Re-run with 'gh pr merge --squash' (optionally with --delete-branch)." >&2
        exit 2
    fi
done <<< "$(runs_of "$command" 'gh[[:space:]]+pr[[:space:]]+merge')"

exit 0
