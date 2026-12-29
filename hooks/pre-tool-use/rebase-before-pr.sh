#!/usr/bin/env bash
# rebase-before-pr.sh
# Blocks gh pr create and skali-work pr create when the current branch conflicts with origin/main.
# A branch that is only behind main is allowed: pull requests are
# squash-merged, so it needs no rebase. The check uses git merge-tree,
# which leaves the branch and the working tree untouched.
# Silent on allow. Names the conflicting files on stderr and exits 2 on deny.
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

# Only gate on opening a pull request: a create that the shell runs, not the
# words in quoted text, a heredoc or a comment
[[ "$command" == *create* ]] || exit 0

# shellcheck source=../lib/command-code.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/command-code.sh"

if [[ -z "$(runs_of "$command" '(gh|skali-work)[[:space:]]+pr[[:space:]]+create')" ]]; then
    exit 0
fi

# Fetch latest origin/main so local tracking ref is up to date
git fetch origin main --quiet 2>/dev/null || true

# Without origin/main there is nothing to compare with
if ! git rev-parse --verify --quiet origin/main > /dev/null; then
    exit 0
fi

# Exit 1 means the merge has conflicts; after the tree id, the output
# lists the conflicting files
rc=0
output="$(git merge-tree --write-tree --name-only --no-messages origin/main HEAD 2>/dev/null)" || rc=$?

if [[ $rc -eq 1 ]]; then
    echo "Refused: this branch conflicts with origin/main in:" >&2
    printf '%s\n' "$output" | tail -n +2 | sed '/^$/d; s/^/  /' >&2
    echo "Resolve the conflict (for example with a rebase on origin/main) before opening a PR." >&2
    echo "A subagent does not rewrite history on its own: report this to the user." >&2
    exit 2
fi

exit 0
