#!/bin/bash

# Test: test runs during issue work are scoped and can never hang.
# - test-runner takes a scope, falls back on an older test recipe, runs
#   in the foreground with the maximum timeout and never polls.
# - issue-runner passes a scope in RED/GREEN/REFACTOR and runs the full
#   suite once in Step 7, with the selftest only for recipe changes.
# - lint-checker follows the same timeout rule.

RUNNER="agents/test-runner.md"
ISSUE="agents/issue-runner.md"
LINT="agents/lint-checker.md"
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

# Print one section of a file: from the line matching $2 up to, but not
# including, the next line matching $3.
section() {
    awk -v start="$2" -v stop="$3" '
        $0 ~ start {on=1; print; next}
        on && $0 ~ stop {exit}
        on {print}
    ' "$1"
}

get_frontmatter() {
    awk '/^---$/{c++; if(c==2) exit} c==1 && !/^---$/{print}' "$1"
}

# ── test-runner ──────────────────────────────────────────────────────────────

check_criterion "test-runner: tools allow a scoped run such as 'just test hello --rust'" \
    "get_frontmatter '$RUNNER' | grep '^tools:' | grep -qF 'Bash(just test *)'"

check_criterion "test-runner: tools still allow plain 'just test'" \
    "get_frontmatter '$RUNNER' | grep '^tools:' | grep -qF 'Bash(just test),'"

check_criterion "test-runner: tools allow 'just --dump' to check the recipe" \
    "get_frontmatter '$RUNNER' | grep '^tools:' | grep -qF 'Bash(just --dump *)'"

check_criterion "test-runner: documents the three scope flags" \
    "grep -qF -- '--rust' '$RUNNER' && grep -qF -- '--frontend' '$RUNNER' && grep -qF -- '--no-variants' '$RUNNER'"

check_criterion "test-runner: lists --smoke with the other flags, in the description too" \
    "grep '^- [*][*]Flags[*][*]' '$RUNNER' | grep -qF -- '--smoke' && get_frontmatter '$RUNNER' | grep '^description:' | grep -qF -- '--smoke'"

check_criterion "test-runner: says that --smoke goes alone and that only skali has smoke tests" \
    "grep -q -- '.--smoke. goes alone' '$RUNNER' && grep -q 'Only skali has smoke tests' '$RUNNER' && grep -q 'a variant repo says so' '$RUNNER'"

check_criterion "test-runner: checks the test recipe's parameters before a scoped run" \
    "grep -qF 'just --dump --dump-format json' '$RUNNER' && grep -qF 'recipes.test.parameters' '$RUNNER'"

check_criterion "test-runner: falls back to plain just test and says the scope was ignored" \
    "grep -q 'ignored: the test recipe takes no arguments' '$RUNNER'"

check_criterion "test-runner: returns an unknown-target refusal as it is and runs nothing else" \
    "grep -q 'target is unknown' '$RUNNER' && grep -q 'Do not run anything else' '$RUNNER'"

check_criterion "test-runner: sets the Bash timeout to 600000" \
    "grep -qF '600000' '$RUNNER'"

check_criterion "test-runner: forbids background runs" \
    "grep -q 'Never set .run_in_background.' '$RUNNER'"

check_criterion "test-runner: forbids polling and sleep/until loops" \
    "grep -q 'Never poll an output file' '$RUNNER' && grep -q 'Never write .sleep., .until.' '$RUNNER'"

check_criterion "test-runner: reports a timeout and does not retry" \
    "grep -qF 'Test run timed out after 10 minutes' '$RUNNER' && grep -q 'last 30 lines of output' '$RUNNER' && grep -q 'Never run the command a second time' '$RUNNER'"

check_criterion "test-runner: result starts with a Scope line" \
    "grep -qF 'Scope: <what ran>' '$RUNNER'"

check_criterion "test-runner: keeps the 'All tests passed.' result" \
    "grep -qxF 'All tests passed.' '$RUNNER'"

check_criterion "test-runner: skips the selftest when the recipe does not exist" \
    "grep -qF 'recipes.selftest' '$RUNNER' && grep -q 'no selftest recipe' '$RUNNER'"

# ── issue-runner ─────────────────────────────────────────────────────────────

STEP4="\$(section '$ISSUE' '^### Step 4' '^### Step 5')"
STEP7="\$(section '$ISSUE' '^### Step 7' '^### Step 8')"

check_criterion "issue-runner: Step 4 says how to find the target" \
    "echo \"$STEP4\" | grep -qF 'tiles/<id>/' && echo \"$STEP4\" | grep -qF 'backend/crates/<name>/'"

check_criterion "issue-runner: Step 4 documents --rust, --frontend and --no-variants" \
    "echo \"$STEP4\" | grep -qF -- '--rust' && echo \"$STEP4\" | grep -qF -- '--frontend' && echo \"$STEP4\" | grep -qF -- '--no-variants'"

check_criterion "issue-runner: Step 4 names --smoke, that it goes alone and that only skali has smoke tests" \
    "echo \"$STEP4\" | grep -q -- '.--smoke. goes alone' && echo \"$STEP4\" | grep -q 'Only skali has smoke tests' && echo \"$STEP4\" | grep -q 'a variant repo says so'"

check_criterion "issue-runner: Step 4 names what keeps the variants in the run" \
    "echo \"$STEP4\" | grep -qF 'variants/' && echo \"$STEP4\" | grep -qF 'skali.just' && echo \"$STEP4\" | grep -qF 'scripts/' && echo \"$STEP4\" | grep -q 'migrations'"

check_criterion "issue-runner: RED passes a scope to test-runner" \
    "section '$ISSUE' '^[*][*]RED[*][*]' '^[*][*]GREEN[*][*]' | grep -q 'test-runner agent with scope'"

check_criterion "issue-runner: GREEN passes a scope to test-runner" \
    "section '$ISSUE' '^[*][*]GREEN[*][*]' '^[*][*]COMMIT[*][*]' | grep -q 'test-runner agent again with this cycle.s scope'"

check_criterion "issue-runner: REFACTOR passes a scope to test-runner" \
    "section '$ISSUE' '^[*][*]REFACTOR' '^### Step 5' | grep -q 'test-runner agent with this cycle.s scope'"

check_criterion "issue-runner: Step 4 has no unscoped test-runner call" \
    "! echo \"$STEP4\" | grep -q 'test-runner agent to run the test suite'"

check_criterion "issue-runner: Step 7 runs the full suite once, with no scope" \
    "[ \"\$(echo \"$STEP7\" | grep -c 'test-runner agent to run the test suite')\" = 1 ] && echo \"$STEP7\" | grep -q 'with no scope'"

check_criterion "issue-runner: Step 7 still runs lint-checker" \
    "echo \"$STEP7\" | grep -q 'lint-checker agent'"

check_criterion "issue-runner: Step 7 runs the selftest only for recipe or script changes" \
    "echo \"$STEP7\" | grep -q 'test-runner agent to run the selftest' && echo \"$STEP7\" | grep -qF 'skali.just' && echo \"$STEP7\" | grep -qF 'scripts/' && echo \"$STEP7\" | grep -q 'do not run the selftest: CI runs it'"

check_criterion "issue-runner: forbids polling or looping on a test run" \
    "grep -q 'Never poll or loop' '$ISSUE'"

check_criterion "issue-runner: test runs go through test-runner only" \
    "grep -q 'Test runs go through the test-runner agent only' '$ISSUE'"

check_criterion "issue-runner: still has no just command in its own tools" \
    "! get_frontmatter '$ISSUE' | grep '^tools:' | grep -q 'just'"

# ── lint-checker ─────────────────────────────────────────────────────────────

check_criterion "lint-checker: sets the Bash timeout to 600000" \
    "grep -qF '600000' '$LINT'"

check_criterion "lint-checker: forbids background runs, polling and loops" \
    "grep -q 'Never set .run_in_background.' '$LINT' && grep -q 'Never poll an output file' '$LINT' && grep -q 'Never write .sleep., .until.' '$LINT'"

check_criterion "lint-checker: reports a timeout instead of looping" \
    "grep -qF 'Lint run timed out after 10 minutes' '$LINT' && grep -q 'Never run the command a second time' '$LINT'"

# ── README ───────────────────────────────────────────────────────────────────

check_criterion "README: shows a scoped test-runner call" \
    "grep -qF 'just test hello --rust --no-variants' README.md"

check_criterion "README: shows the smoke test run" \
    "grep -qF 'just test --smoke' README.md"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All scoped-test-run tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
