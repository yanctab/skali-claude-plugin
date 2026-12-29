#!/usr/bin/env bash
# refuse-commit-on-main.sh
# Refuses git commit when the branch it commits to is main or master: the
# branch of the folder that the commit runs in, after an earlier cd or
# git switch in the command and with git's own -C.
# Silent on allow. Writes a one-line refusal to stderr and exits 2 on deny.
#
# Hook event: PreToolUse
# Matcher: Bash

set -euo pipefail

# Read the PreToolUse JSON payload from stdin
payload="$(cat)"

# Extract tool_input.command; empty string if absent
command="$(printf '%s' "$payload" | jq -r '.tool_input.command // ""')"

# The directory the command starts in
start_dir="$(printf '%s' "$payload" | jq -r '.cwd // ""')"

# shellcheck source=lib/git-push.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/git-push.sh"
# only what the shell runs: not a word in quoted text, a heredoc or a comment
command="$(command_code "$command")"
find_git_commits "$command" "${start_dir:-$PWD}"

for branch in "${GIT_COMMIT_BRANCHES[@]+"${GIT_COMMIT_BRANCHES[@]}"}"; do
    if [[ "$branch" == "main" || "$branch" == "master" ]]; then
        echo "Refused: cannot commit directly to '$branch'. Create a feature branch first:" >&2
        echo "  git checkout -b <your-slice-branch>" >&2
        exit 2
    fi
done

exit 0
