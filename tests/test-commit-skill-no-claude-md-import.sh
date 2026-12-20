#!/bin/bash

# Test suite for commit skill:
# Verifies that CLAUDE.md citations are removed, the Conventional Commits
# template is inlined, and the Step 0 guard prose is removed.

COMMIT_SKILL="skills/commit/SKILL.md"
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

# Criterion 1: No CLAUDE.md citation in the skill body
check_criterion "commit-skill: no CLAUDE.md citation" \
    "! grep -q 'CLAUDE\.md' '$COMMIT_SKILL'"

# Criterion 2: Conventional Commits template shape is inlined
check_criterion "commit-skill: type/scope/summary template line inlined" \
    "grep -q '<type>(<scope>): <summary>' '$COMMIT_SKILL'"

# Criterion 3a: Allowed types list includes 'feat'
check_criterion "commit-skill: allowed types list includes feat" \
    "grep -qE '\bfeat\b' '$COMMIT_SKILL'"

# Criterion 3b: Allowed types list includes 'fix'
check_criterion "commit-skill: allowed types list includes fix" \
    "grep -qE '\bfix\b' '$COMMIT_SKILL'"

# Criterion 4: 72-char subject rule is present
check_criterion "commit-skill: 72-char subject rule inlined" \
    "grep -q '72' '$COMMIT_SKILL'"

# Criterion 5: Breaking-change footer convention is present
check_criterion "commit-skill: breaking-change footer convention inlined" \
    "grep -qi 'breaking change' '$COMMIT_SKILL'"

# Criterion 6: Step 0 'Guard: never commit to main' prose is removed
check_criterion "commit-skill: Step 0 guard prose removed" \
    "! grep -q 'Guard: never commit to main' '$COMMIT_SKILL'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All commit-skill tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
