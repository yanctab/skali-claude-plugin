#!/bin/bash

# Test suite for issue-slicer tempfile path
# Verifies that the issue-slicer agent uses mktemp instead of a hardcoded
# /tmp/slice-<N>.md path so concurrent invocations do not collide.

ISSUE_SLICER_AGENT="agents/issue-slicer.md"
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

# Criterion 1: no literal /tmp/slice-<N>.md reference
check_criterion "issue-slicer: no literal /tmp/slice-<N>.md path" \
    "! grep -qF '/tmp/slice-' '$ISSUE_SLICER_AGENT'"

# Criterion 2: mktemp invocation with slice-<N> template fragment
check_criterion "issue-slicer: mktemp invocation with slice-<N> template fragment" \
    "grep -q 'mktemp.*slice-' '$ISSUE_SLICER_AGENT'"

# Criterion 3: --body-file uses a shell variable (not a literal path)
check_criterion "issue-slicer: --body-file uses shell variable form" \
    "grep -qE '\-\-body-file \"\\\$[A-Za-z_]+\"' '$ISSUE_SLICER_AGENT'"

# Criterion 4: --title and --assignee @me are preserved on gh issue create line
check_criterion "issue-slicer: --title argument preserved on gh issue create line" \
    "grep -qE 'gh issue create.*--title' '$ISSUE_SLICER_AGENT'"

check_criterion "issue-slicer: --assignee @me argument preserved on gh issue create line" \
    "grep -qE 'gh issue create.*--assignee @me|--assignee @me.*gh issue create' '$ISSUE_SLICER_AGENT'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All issue-slicer tempfile tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
