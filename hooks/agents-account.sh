#!/usr/bin/env bash
# agents-account.sh
# Makes the session use the agents' accounts, on GitHub for gh and git and on
# Gitea for gt and git, by adding
# to CLAUDE_ENV_FILE, which every Bash command of the session reads first.
# Says which account the session is on, and what is left to set up.
# Never stops a session from starting: it always exits 0.
#
# Hook event: SessionStart

set -uo pipefail

cat > /dev/null 2>&1 || true # the payload is not needed

# shellcheck source=lib/agents-account.sh
if ! source "${BASH_SOURCE[0]%/*}/lib/agents-account.sh" 2> /dev/null; then
    echo "The skali plugin could not check the GitHub account of this session."
    exit 0
fi

account_check

if [[ -n "$ACCOUNT_ENV" ]]; then
    if [[ -z "${CLAUDE_ENV_FILE:-}" ]] || ! printf '%s\n' "$ACCOUNT_ENV" >> "$CLAUDE_ENV_FILE"; then
        ACCOUNT_STATUS=2
        ACCOUNT_MESSAGE="This session could not be switched to the agents' GitHub account (no CLAUDE_ENV_FILE): gh and git use your own login."
    fi
fi

gitea_check
if [[ -n "$GITEA_ENV" && -n "${CLAUDE_ENV_FILE:-}" ]]; then
    printf '%s\n' "$GITEA_ENV" >> "$CLAUDE_ENV_FILE" ||
        GITEA_MESSAGE="This session could not be logged in to Gitea: CLAUDE_ENV_FILE cannot be written."
fi
[[ -z "$GITEA_MESSAGE" ]] || ACCOUNT_MESSAGE+=" $GITEA_MESSAGE"

# A warning is for the developer as well as for Claude
if [[ $ACCOUNT_STATUS -eq 0 ]]; then
    filter='{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $m}}'
else
    filter='{systemMessage: $m, hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $m}}'
fi
jq -n --arg m "$ACCOUNT_MESSAGE" "$filter" 2> /dev/null || printf '%s\n' "$ACCOUNT_MESSAGE"
exit 0
