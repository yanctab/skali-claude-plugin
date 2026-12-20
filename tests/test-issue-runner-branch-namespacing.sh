#!/bin/bash

# Test suite for issue-runner agent branch namespacing:
# Verifies that the prd-slug optional input is documented in Step 1,
# that Step 3 documents both branch shapes, and that the single-slice
# branch shape is still present for backward compatibility.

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

# Criterion (a): Step 1 mentions the optional prd-slug input
check_criterion "issue-runner: Step 1 documents optional prd-slug input" \
    "grep -q 'prd-slug' '$AGENT'"

# Criterion (b): Step 3 contains the dual branch pattern with prd-slug prefix
check_criterion "issue-runner: Step 3 contains <type>/<prd-slug>/<slice-slug> pattern" \
    "grep -q '<type>/<prd-slug>/<slice-slug>' '$AGENT'"

# Criterion (c): Step 3 still contains the single-slice branch pattern for backward compat
check_criterion "issue-runner: Step 3 still documents single-slice <type>/<slice-slug> pattern" \
    "grep -q '<type>/<slice-slug>' '$AGENT'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All issue-runner branch-namespacing tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
