#!/bin/bash

# Test suite for the try skill, which runs the recipe `just try` of a repo.
# The skill is prose, so these check what it tells Claude to do.

SKILL="skills/try/SKILL.md"
COMMAND="commands/try.md"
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

# the skill's text on one line, so that a phrase may wrap
says() { tr -s '\n ' ' ' < "$SKILL" 2> /dev/null | grep -qF -- "$1"; }

check_criterion "the command includes the skill" \
    "grep -qF '$SKILL' $COMMAND"
check_criterion "the command passes the numbers to the skill" \
    "grep -qF '\$ARGUMENTS' $COMMAND"
check_criterion "the skill runs the recipe with the numbers" \
    "grep -qxF 'just try <numbers>' $SKILL"
check_criterion "without a number the recipe runs on plain main" \
    "says 'With no number, run \`just try\`: the test environment goes back to plain \`main\`.'"
check_criterion "the run ends with the address" \
    "says 'end with the address'"
check_criterion "a failed run ends with what failed and where to look" \
    "says 'what failed and where to look'"

check_criterion "a database that does not fit: the skill shows which migrations" \
    "says 'the test database does not fit' && says 'every line that names a migration'"
check_criterion "a database that does not fit: the skill asks the developer" \
    "says 'ask the developer whether the test database may be deleted'"
check_criterion "the flag that recreates the database is run only after a yes" \
    "says 'Only after a yes, run' && grep -qxF 'just try --recreate-database <numbers>' $SKILL"

check_criterion "the skill never picks the flag by itself" \
    "says 'Never add \`--recreate-database\` by yourself'"
check_criterion "the skill never picks another pull request by itself" \
    "says 'Never add, drop, replace or reorder a pull request by yourself'"
check_criterion "the command may only be run by the developer" \
    "grep -qx 'disable-model-invocation: true' $COMMAND"

check_criterion "a conflict or a refused fork is reported as the recipe says it" \
    "says 'A conflict or a refused pull request from a fork is reported as the recipe says it'"
check_criterion "the skill does not try to solve them" \
    "says 'do not try to solve it'"

check_criterion "the skill looks for the recipe first" \
    "grep -qxF 'just --show try' $SKILL"
check_criterion "in a repo without the recipe the skill says so and stops" \
    "says 'say that this repo has no recipe \`try\`, and stop'"
for f in $SKILL $COMMAND; do
    check_criterion "$f allows looking for the recipe" \
        "grep '^allowed-tools:' $f | grep -qF 'Bash(just --show try)'"
done

check_criterion "the README describes the skill and names the recipe" \
    "grep -qF '**\`/skali:try [numbers]\`**' README.md && grep -qF '\`just try\`' README.md"
check_criterion "the README lists the command" \
    "grep -qF '| \`/skali:try [numbers]\` |' README.md"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All try tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
