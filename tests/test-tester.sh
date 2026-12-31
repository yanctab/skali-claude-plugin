#!/bin/bash

# Test suite for the tester skill. The skill is prose, so these check what
# it tells Claude to do.

SKILL="skills/tester/SKILL.md"
COMMAND="commands/tester.md"
ERRORS=0

check_criterion() {
    if eval "$2"; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        ERRORS=$((ERRORS + 1))
    fi
}

# the skill's text on one line, so that a phrase may wrap
says() { tr -s '\n ' ' ' < "$SKILL" | grep -qF -- "$1"; }

check_criterion "the command includes the skill and passes on what to test" \
    "grep -qF '$SKILL' $COMMAND && grep -qF '\$ARGUMENTS' $COMMAND"
check_criterion "Claude may invoke the command itself" \
    "! grep -q 'disable-model-invocation' $COMMAND"
check_criterion "it changes no code and writes nothing on GitHub" \
    "says 'Change no code, and do not commit, push, merge, or write on GitHub.'"
check_criterion "it cannot edit files in place" \
    "! grep '^allowed-tools:' $SKILL $COMMAND | grep -qw Edit"
check_criterion "it uses a database of its own" \
    "says 'Use a database of your own, never the shared \`skali\` database'"
check_criterion "it stops only what it started" \
    "says 'Never stop a program that you did not start.'"
check_criterion "it does not delete the cluster's data" \
    "says 'never run \`just cluster-down\`'"
check_criterion "it looks at its screenshots" "says 'open it and look at it'"
check_criterion "it tests on a phone" "says 'on a phone (375 px)'"
check_criterion "a check it could not do is not passed" \
    "says 'is **not tested**, never passed'"
check_criterion "the tester tries main after the merge, in the test environment" \
    "says 'You test after the merge' && says 'the deployed image in the test environment, on the latest \`main\`'"
check_criterion "the round is once per PRD, through its user stories" \
    "says 'Your round comes once per PRD' && says 'go through its user stories'"
check_criterion "only what the automated tests do not cover" \
    "says 'only what the automated tests do not cover'"
check_criterion "a fault becomes a new issue or a fix pull request" \
    "says 'becomes a new issue or a fix pull request'"
check_criterion "on Gitea it tests the stories in To test" \
    "says 'yours are those with the status \`to-test\`'"
check_criterion "it writes the result of each story" \
    "says '\`skali-work story pass <number> --body-file <file>\`' && says '\`skali-work story fail <number> --body-file <file>\`'"
check_criterion "a story that was not tested in full stays in To test" \
    "says 'You could not test it all, a person has to judge it, or it only has remarks:** leave it in'"
check_criterion "a report names the commit" "says 'what was tested, the commit, and the verdict'"
check_criterion "the README lists the command" "grep -qF '| \`/skali:tester [pull request]\` |' README.md"

check_criterion "it stops at a safe point when it is asked to stop" \
    "says '**When you are asked to stop**' && says 'the stories you have not passed or failed yet stay in \"To test\"'"
echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All tester tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
