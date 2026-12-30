#!/usr/bin/env bash
# guard-sync.sh
# `just sync` in skali-factory opens a pull request on GitHub, as the developer.
# Only the session that orchestrates may run it.
# Silent on allow. Writes the reason to stderr and exits 2 on deny.
#
# Hook event: PreToolUse
# Matcher: Bash

set -euo pipefail

payload="$(cat)"
command="$(jq -r '.tool_input.command // empty' <<< "$payload" 2> /dev/null || true)"
[[ "$command" == *sync* ]] || exit 0
# only what the shell runs: not a word in quoted text, a heredoc or a comment
# shellcheck source=lib/command-code.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/command-code.sh"
command="$(command_code "$command")"
# at the start of a command: `just ... sync <project> <repo>` or its script.
# sync must be the recipe: the first word after just's own options and
# overrides, so that `just run demo teams sync` (a tile's sync) is not refused.
start='(^|[;&|({]|\$\(|`|!|\bif|\belif|\bwhile|\buntil|\bdo|\bthen|\belse|\beval)[[:space:]]*([A-Za-z_]+=[^[:space:]]*[[:space:]]+)*'
word='[^[:space:];&|]'
options="([[:space:]]+(-(f|d)|--(justfile|working-directory|dotenv-filename|dotenv-path|shell|set))[[:space:]]+$word+|[[:space:]]+-$word*|[[:space:]]+[A-Za-z_]+=$word*)*"
if ! grep -qE "$start(([^[:space:]]*/)?just$options[[:space:]]+sync[[:space:]]+$word|((ba)?sh[[:space:]]+)?$word*scripts/sync\.sh)" <<< "$command"; then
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
exit 0
