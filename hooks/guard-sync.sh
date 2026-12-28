#!/usr/bin/env bash
# guard-sync.sh
# `just sync` in skali-factory brings work to GitHub, as the developer. Only the
# session that orchestrates may run it, and Claude Code asks the developer before
# it puts anything on main there.
# Silent on allow. Writes the reason to stderr and exits 2 on deny.
#
# Hook event: PreToolUse
# Matcher: Bash

set -euo pipefail

payload="$(cat)"
command="$(jq -r '.tool_input.command // empty' <<< "$payload" 2> /dev/null || true)"
[[ "$command" == *sync* ]] || exit 0
# at the start of a command: `just ... sync <project> <repo>` or its script
start='(^|[;&|({]|\$\(|`|!|\bif|\belif|\bwhile|\buntil|\bdo|\bthen|\belse)[[:space:]]*([A-Za-z_]+=[^[:space:]]*[[:space:]]+)*'
if ! grep -qE "$start(([^[:space:]]*/)?just([[:space:]]+[^;&|]*)?[[:space:]]sync[[:space:]]+[^[:space:];&|]|((ba)?sh[[:space:]]+)?[^[:space:];&|]*scripts/sync\.sh)" <<< "$command"; then
    exit 0
fi

# The last role that this session was given, from its own record.
transcript="$(jq -r '.transcript_path // empty' <<< "$payload" 2> /dev/null || true)"
role=""
if [[ -r "$transcript" ]]; then
    role="$(jq -rR 'fromjson? | select(.message.content != null)
        | if .type == "assistant" then .message.content[]? | select(type == "object" and .type == "tool_use" and .name == "Skill") | .input.skill // empty
          elif .type == "user" and (.message.content | type) == "string" then .message.content | select(startswith("<command-"))
              | capture("<command-name>/(?<name>[^<]+)</command-name>").name
          else empty end
        | ltrimstr("skali:") | select(IN("orchestrate", "worker", "tester"))' "$transcript" 2> /dev/null | tail -n 1)" || role=""
fi
if [[ "$role" != orchestrate ]]; then
    echo "Refused: only the session that orchestrates syncs to GitHub (/skali:orchestrate). The developer can run it in a terminal of their own." >&2
    exit 2
fi

if [[ "$command" == *--main* ]]; then
    jq -n '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "ask",
        permissionDecisionReason: "This puts the work on main on GitHub, as you."}}'
fi
exit 0
