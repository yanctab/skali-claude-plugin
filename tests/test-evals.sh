#!/bin/bash

# Test runner for claude plugin eval suite
# Verifies eval case structure, then invokes claude plugin eval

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

# Criterion 1: eval case directories and prompt files must exist
check_criterion 'tests/evals/issue-runner/prompt.md exists' \
    "[ -f 'tests/evals/issue-runner/prompt.md' ]"
check_criterion 'tests/evals/prd-researcher/prompt.md exists' \
    "[ -f 'tests/evals/prd-researcher/prompt.md' ]"
check_criterion 'tests/evals/issue-slicer/prompt.md exists' \
    "[ -f 'tests/evals/issue-slicer/prompt.md' ]"

check_criterion 'tests/evals/issue-runner grader file exists' \
    "ls tests/evals/issue-runner/graders/*.md >/dev/null 2>&1"
check_criterion 'tests/evals/prd-researcher grader file exists' \
    "ls tests/evals/prd-researcher/graders/*.md >/dev/null 2>&1"
check_criterion 'tests/evals/issue-slicer grader file exists' \
    "ls tests/evals/issue-slicer/graders/*.md >/dev/null 2>&1"
check_criterion 'tests/evals/pr-reviewer/prompt.md exists' \
    "[ -f 'tests/evals/pr-reviewer/prompt.md' ]"
check_criterion 'tests/evals/pr-reviewer grader file exists' \
    "ls tests/evals/pr-reviewer/graders/*.md >/dev/null 2>&1"
check_criterion 'tests/evals/loop-orchestrator/prompt.md exists' \
    "[ -f 'tests/evals/loop-orchestrator/prompt.md' ]"
check_criterion 'tests/evals/loop-orchestrator grader file exists' \
    "ls tests/evals/loop-orchestrator/graders/*.md >/dev/null 2>&1"

echo ""
if [ $ERRORS -gt 0 ]; then
    echo "$ERRORS structural check(s) failed."
    exit 1
fi

echo "Structural checks passed."
echo ""

# The live eval run starts Claude sessions, takes minutes and costs tokens,
# so it is opt-in: `just evals` sets SKALI_RUN_EVALS=1. `just test` only does
# the structural checks above.
if [ "${SKALI_RUN_EVALS:-0}" != "1" ]; then
    echo "SKIP: live eval run not requested (run just evals)"
    exit 0
fi

if ! command -v claude >/dev/null 2>&1; then
    echo "SKIP: claude CLI not installed; skipping live eval run (run just setup to enable)"
    exit 0
fi

# Run the eval suite and forward its exit status
claude plugin eval tests/evals/ --trust-plugin --no-publish --allow-tools Bash Write Edit
EVAL_EXIT=$?

echo ""
if [ $EVAL_EXIT -eq 0 ]; then
    echo "All eval tests passed."
fi

exit $EVAL_EXIT
