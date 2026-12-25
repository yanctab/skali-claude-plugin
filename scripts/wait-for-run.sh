#!/usr/bin/env bash
# Waits for a command that Claude Code moved to the background.
#   wait-for-run.sh <output file>
#
# Claude Code moves a background subagent's command to the background after
# 3 minutes, whatever its timeout. An agent that then ends its turn looks
# finished to its caller. This script lets it wait inside its turn instead,
# in steps short enough not to be moved to the background themselves.
#
# Prints "Run ended: <how>" and the output once the run has ended, or "Still
# running". Exits 0 for both, 2 when the file cannot be read.
set -euo pipefail

file="${1:-}"
step="${WAIT_FOR_RUN_SECONDS:-150}"

if [[ ! -r "$file" ]]; then
    echo "cannot read the output file: ${file:-none given}" >&2
    exit 2
fi

deadline=$((SECONDS + step))
while true; do
    # Claude Code ends the file with this line when the command has ended
    last="$(tail -n 1 "$file")"
    if [[ "$last" =~ ^\[(exited\ with\ code\ [0-9]+|killed)\]$ ]]; then
        echo "Run ended: ${BASH_REMATCH[1]}"
        tail -n 200 "$file"
        exit 0
    fi
    [[ $SECONDS -lt $deadline ]] || break
    sleep 2
done
echo "Still running"
