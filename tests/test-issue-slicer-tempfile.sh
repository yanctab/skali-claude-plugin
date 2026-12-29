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

# Criterion 4: --title is on the way to skali-work, which assigns the story
check_criterion "issue-slicer: --title argument preserved on the skali-work story create line" \
    "grep -qE 'skali-work story create.*--title' '$ISSUE_SLICER_AGENT'"

# Criterion 5: the Write tool refuses an existing file that it has not read,
# so mktemp makes a directory and the file in it is new
check_criterion "issue-slicer: mktemp makes a directory, the file in it is new" \
    "grep -qF 'SLICE_BODY=\$(mktemp -d -t slice-<N>.XXXXXX)/body.md' '$ISSUE_SLICER_AGENT'"
check_criterion "issue-slicer: files nothing when the Write fails" \
    "grep -qF 'If the Write fails, stop' '$ISSUE_SLICER_AGENT'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All issue-slicer tempfile tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
