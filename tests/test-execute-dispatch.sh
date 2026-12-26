#!/bin/bash

# Test: skills/execute/SKILL.md documents PRD-dispatch and issue-runner
# fallthrough as described in AC 1 and AC 2 of issue #127.
#
# Static grep-based assertions — no live GitHub calls.

ERRORS=0

check_criterion() {
    local name="$1"
    local check="$2"

    if eval "$check"; then
        echo "PASS: $name"
        return 0
    else
        echo "FAIL: $name"
        ERRORS=$((ERRORS + 1))
        return 1
    fi
}

FILE="skills/execute/SKILL.md"

# AC 1: documents a title-based dispatch rule
check_criterion 'SKILL.md documents a title-based dispatch rule' \
    "grep -qi 'title' '$FILE' && grep -qi 'dispatch\|route\|routes\|routing' '$FILE'"

# AC 1: PRD: prefix routes to loop-orchestrator agent
check_criterion 'SKILL.md documents PRD: prefix routing to loop-orchestrator' \
    "grep -q 'PRD:' '$FILE' && grep -q 'loop-orchestrator' '$FILE'"

# AC 2: non-PRD title falls through to issue-runner
check_criterion 'SKILL.md documents non-PRD fallthrough to issue-runner' \
    "grep -q 'issue-runner' '$FILE'"

# AC 2: local .md-path PRD mode is explicitly marked out of scope
check_criterion 'SKILL.md marks local .md-path PRD mode out of scope' \
    "grep -qi 'out of scope' '$FILE' && grep -qi 'local\|\.md' '$FILE'"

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
    echo "All execute-dispatch tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
