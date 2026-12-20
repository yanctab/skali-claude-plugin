#!/bin/bash

# Test suite for prd-researcher no-import checks (issue #104)
# Validates that agents/prd-researcher.md contains no reference to the
# @../CLAUDE.md import chain or the "it imports the root" directive.

AGENT="agents/prd-researcher.md"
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

# Criterion 1: no @../CLAUDE.md string in the agent body
check_criterion 'no @../CLAUDE.md string' \
    "! grep -q '@\.\./CLAUDE\.md' '$AGENT'"

# Criterion 2: no @${CLAUDE_PLUGIN_ROOT}/CLAUDE.md string in the agent body
check_criterion 'no @${CLAUDE_PLUGIN_ROOT}/CLAUDE.md string' \
    "! grep -q '@\${CLAUDE_PLUGIN_ROOT}/CLAUDE\.md' '$AGENT'"

# Criterion 3: no "it imports the root" phrasing in the agent body
check_criterion 'no "it imports the root" phrasing' \
    "! grep -q 'it imports the root' '$AGENT'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All prd-researcher no-import tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
