#!/usr/bin/env bash
# pre-push-lint-validate.sh
# Runs claude plugin validate on the repo before any git push, when the
# repo being pushed is itself a Claude Code plugin (it has
# .claude-plugin/plugin.json). Other repos are not touched.
# Blocks the push and prints validation errors if it fails.
#
# Hook event: PreToolUse
# Matcher: Bash

set -euo pipefail

payload="$(cat)"
command="$(printf '%s' "$payload" | jq -r '.tool_input.command // ""')"

# Only gate on a push that the shell runs, wherever it sits in a chain
# shellcheck source=lib/git-push.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/git-push.sh"
find_git_pushes "$(command_code "$command")"
if [[ ${#GIT_PUSH_ARGS[@]} -eq 0 ]]; then
    exit 0
fi

# Resolve repo root (works inside a worktree too)
repo_root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
if [[ -z "$repo_root" ]]; then
    exit 0
fi

# Only plugin repos are validated; a skali or variant repo passes through
if [[ ! -f "$repo_root/.claude-plugin/plugin.json" ]]; then
    exit 0
fi

# Without the claude CLI there is nothing to validate with
if ! command -v claude > /dev/null 2>&1; then
    exit 0
fi

output="$(cd "$repo_root" && claude plugin validate . 2>&1)" || {
    echo "Refused: claude plugin validate failed — fix errors before pushing:" >&2
    echo "$output" >&2
    exit 2
}

exit 0
