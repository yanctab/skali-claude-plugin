#!/bin/bash

# Test: all frontend work goes through the frontend-design skill.
# issue-runner loads it, and PRDs and slices that touch UI ask for it.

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

RUNNER="agents/issue-runner.md"
SLICER="agents/issue-slicer.md"
MARK="Frontend: uses the frontend-design skill and the kit catalogue"

# Line number of the first match, so the order of the steps can be checked
line_of() { grep -nF -- "$1" "$2" | head -1 | cut -d: -f1; }

check_criterion "issue-runner loads the skill by its full name" \
    "grep -qF 'frontend-design:frontend-design' $RUNNER"

check_criterion "issue-runner loads the skill before the red-green loop" \
    "[ \"\$(line_of 'frontend-design:frontend-design' $RUNNER)\" -lt \"\$(line_of '### Step 4' $RUNNER)\" ]"

check_criterion "issue-runner reads the kit catalogue, also in a variant repo" \
    "grep -qF '\`frontend/kit/README.md\`' $RUNNER && grep -qF '\`skali/frontend/kit/README.md\`' $RUNNER"

check_criterion "issue-runner never hard-codes a colour" \
    "grep -q 'never hard-code a' $RUNNER"

check_criterion "issue-runner reports the skill in the PR body" \
    "sed -n '/^### Step 8/,/^### Step 9/p' $RUNNER | grep -q 'Frontend designed with'"

for f in agents/tile-researcher.md agents/prd-researcher.md skills/planning-session/SKILL.md; do
    check_criterion "$f marks UI work in the PRD" "grep -qF '$MARK' $f"
done

check_criterion "issue-slicer has the frontend acceptance criterion" \
    "tr -s ' \n' ' ' < $SLICER | grep -qF -- '- [ ] Designed with the frontend-design skill; uses only kit components and theme roles.'"

check_criterion "README.md and CLAUDE.md document the rule" \
    "grep -qF 'frontend-design:frontend-design' README.md && grep -qF 'frontend-design:frontend-design' CLAUDE.md"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All frontend-design tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
