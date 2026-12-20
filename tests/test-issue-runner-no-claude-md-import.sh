#!/bin/bash

# Test suite for issue-runner agent body:
# Verifies that hook-enforced rules have been removed and that
# the two inline-only rules (just-recipe abstraction, Conventional Commits)
# are still present without CLAUDE.md citations.

AGENT="agents/issue-runner.md"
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

# Criterion 1: Step 2 no longer contains the .claude/CLAUDE.md import directive
check_criterion "issue-runner: Step 2 has no .claude/CLAUDE.md import directive" \
    "! grep -q '\.claude/CLAUDE\.md' '$AGENT'"

# Also check for @../CLAUDE.md reference
check_criterion "issue-runner: no @../CLAUDE.md reference" \
    "! grep -q '@\.\./CLAUDE\.md' '$AGENT'"

# Criterion 2: Step 2 still states just-recipe abstraction rule inline
check_criterion "issue-runner: just-recipe abstraction rule present inline" \
    "grep -q 'go through .just. recipes' '$AGENT'"

# Criterion 3: Step 3 no longer contains the 'Never run tdd cycles on main.' sentence
check_criterion "issue-runner: Step 3 has no 'Never run tdd cycles on main.' sentence" \
    "! grep -q 'Never run tdd cycles on main' '$AGENT'"

# Criterion 4: Step 4 still contains the Conventional Commits template line inline
check_criterion "issue-runner: Step 4 Conventional Commits template present inline" \
    "grep -q '<type>(<scope>): <criterion summary>' '$AGENT'"

# Criterion 4b: No 'per CLAUDE.md' citation in Step 4
check_criterion "issue-runner: no 'per CLAUDE.md' citation in Conventional Commits block" \
    "! grep -q 'per CLAUDE\.md\|per repo convention in.*CLAUDE\.md' '$AGENT'"

# Criterion 5: Step 8 no longer contains the squash-merge reminder referencing CLAUDE.md
check_criterion "issue-runner: Step 8 has no squash-merge CLAUDE.md citation" \
    "! grep -q 'squash-merge (per repo convention in' '$AGENT'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All issue-runner no-claude-md-import tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
