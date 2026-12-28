#!/bin/bash

# Test: a session runs a whole PRD by itself, one merge at a time.

FILE="skills/execute/SKILL.md"
ERRORS=0

check_criterion() {
    if eval "$2"; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        ERRORS=$((ERRORS + 1))
    fi
}

check_criterion 'Claude may start the command itself' \
    "! grep -q 'disable-model-invocation' commands/execute.md"
check_criterion 'but only for an issue it was given' \
    "grep -q 'Never pick an issue yourself' commands/execute.md"
check_criterion 'a PRD goes on after each merge, waiting in the background' \
    "grep -q 'skali-wait-for-merge <url>' '$FILE' && grep -q 'run_in_background' '$FILE'"

# skali-wait-for-merge, with a gh that answers from a file, one line a call
DIR="$(mktemp -d)"
trap 'rm -rf "$DIR"' EXIT
printf '%s\n' '#!/bin/bash' 'line="$(head -n 1 "$ANSWERS")"' 'sed -i 1d "$ANSWERS"' \
    '[ "$line" != fail ] || exit 1' 'echo "$line"' > "$DIR/gh"
sed -i '2i [ "$1" != event ] || { shift 2; . "$LISTENER"; exit; }' "$DIR/gh"
echo 'exit 1' > "$DIR/none"
# says that it listens, notes each time, and ends as GitHub's does
printf '%s\n' '[ "$1" != --help ] || exit 0' 'echo x >> "$LISTENER.times"' \
    'echo "Listening for events." >&2' 'sleep 0.3; exit "${LISTENER_ENDS:-0}"' > "$DIR/listener"
chmod +x "$DIR/gh"
wait_for() {
    printf '%s\n' "$@" > "$DIR/answers"
    rm -f "$DIR/listener.times"
    LISTENER="${LISTENER:-$DIR/none}" ANSWERS="$DIR/answers" WAIT_FOR_MERGE_SECONDS=0 PATH="$DIR:$PATH" \
        bin/skali-wait-for-merge https://github.com/acme/app/pull/7 2>&1
    echo "exit $?"
}
check_criterion 'waits past an open pull request and a failed call, until the merge' \
    "[ \"\$(wait_for OPEN fail OPEN MERGED)\" = \$'merged: https://github.com/acme/app/pull/7\\nexit 0' ]"
check_criterion 'a closed pull request is not taken for a merged one' \
    "wait_for OPEN CLOSED | grep -qx 'exit 1'"
listened() { cat "$DIR/listener.times" 2> /dev/null | wc -l; }
export LISTENER="$DIR/listener"
check_criterion 'on GitHub it listens, and reads the pull request after each event' \
    "wait_for OPEN OPEN MERGED | grep -qx 'exit 0' && [ \"\$(listened)\" -eq 3 ]"
check_criterion 'and after an hour without one' \
    "LISTENER_ENDS=8 wait_for OPEN MERGED | grep -qx 'exit 0' && [ \"\$(listened)\" -eq 2 ]"
check_criterion 'when GitHub refuses to listen, it asks instead' \
    "LISTENER_ENDS=1 wait_for OPEN OPEN OPEN MERGED | grep -qx 'exit 0' && [ \"\$(listened)\" -eq 1 ]"
unset LISTENER
check_criterion 'it asks less and less often, up to every five minutes' \
    "grep -q '^longest=300$' bin/skali-wait-for-merge && grep -qF 'pause * 2 < longest' bin/skali-wait-for-merge"
check_criterion 'gives up when the pull request cannot be read' \
    "wait_for fail fail fail fail fail fail fail fail fail fail | grep -qx 'exit 2'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All execute-prd tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
