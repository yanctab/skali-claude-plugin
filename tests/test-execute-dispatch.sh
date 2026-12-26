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

# the skill's text on one line, so that a phrase may wrap
text() { tr -s '\n ' ' ' < "$FILE"; }

check_criterion 'SKILL.md sends frontend work to issue-runner too' \
    "text | grep -qF 'Frontend work goes to it like any other issue.'"
check_criterion 'SKILL.md finishes a branch the agent left with the same agents' \
    "text | grep -qF 'If the agent stops before the pull request is open, finish its branch with the same agents'"
check_criterion 'issue-runner says that it loads the frontend-design skill' \
    "grep -m1 '^description:' agents/issue-runner.md | grep -qF 'Loads the frontend-design skill itself'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All execute-dispatch tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
