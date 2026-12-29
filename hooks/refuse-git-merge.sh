#!/usr/bin/env bash
# refuse-git-merge.sh
# Refuses any git merge invocation outright.
# Silent on allow. Writes the reason to stderr, which is what Claude is
# shown, and exits 2 on deny.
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

[[ "$command" == *merge* ]] || exit 0

# shellcheck source=lib/command-code.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/command-code.sh"

# `git merge` run by the shell, as a whole word: not git merge-base and the
# like, and not the words in quoted text, a heredoc or a comment. git's own
# options may come before it, with their values: git -C <folder> merge
git_merge='git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+merge'
if [[ -z "$(runs_of "$command" "$git_merge")" ]]; then
    exit 0
fi

echo "Refused: git merge is disabled in this plugin. Pull requests are squash-merged (gh pr merge --squash)." >&2
echo "A branch of your own that conflicts with main: rebase it on origin/main." >&2
exit 2
