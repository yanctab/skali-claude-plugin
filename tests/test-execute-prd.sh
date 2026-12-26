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
chmod +x "$DIR/gh"
wait_for() {
    printf '%s\n' "$@" > "$DIR/answers"
    ANSWERS="$DIR/answers" WAIT_FOR_MERGE_SECONDS=0 PATH="$DIR:$PATH" \
        bin/skali-wait-for-merge https://github.com/acme/app/pull/7 2>&1
    echo "exit $?"
}
check_criterion 'waits past an open pull request and a failed call, until the merge' \
    "[ \"\$(wait_for OPEN fail OPEN MERGED)\" = \$'merged: https://github.com/acme/app/pull/7\\nexit 0' ]"
check_criterion 'a closed pull request is not taken for a merged one' \
    "wait_for OPEN CLOSED | grep -qx 'exit 1'"
check_criterion 'gives up when the pull request cannot be read' \
    "wait_for fail fail fail fail fail fail fail fail fail fail | grep -qx 'exit 2'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All execute-prd tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
