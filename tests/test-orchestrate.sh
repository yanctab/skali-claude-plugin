#!/bin/bash

# Test suite for the orchestrate skill. The skill is prose, so these check
# what it tells Claude to do.

SKILL="skills/orchestrate/SKILL.md"
COMMAND="commands/orchestrate.md"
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

check_criterion "the command includes the skill" "grep -qF '$SKILL' $COMMAND"
check_criterion "Claude may invoke the command itself" \
    "! grep -q 'disable-model-invocation' $COMMAND"
check_criterion "the script it runs exists" "[ -x scripts/list-prds.sh ] && says 'scripts/list-prds.sh'"
check_criterion "one PRD per session" "says 'One PRD per session, and one session per PRD.'"
check_criterion "a single issue may also go to a session" \
    "says 'A single issue may also go to a session'"
check_criterion "PRDs that change the same files do not run together" \
    "says 'Two PRDs that change the same files go after each other'"
check_criterion "the developer approves before the sessions are told" \
    "says 'After the developer'\''s yes, send each session one message'"
check_criterion "it passes on only what the developer approved" \
    "says 'Pass on only what the developer approved'"
check_criterion "the sessions execute a PRD each" \
    "says 'Ask it to run \`skali:execute\` with the number of its PRD.'"
check_criterion "the developer sees what each session works on" \
    "says '| Session | PRD | Now | Done | Waits for |'"
check_criterion "the tester gets the pull requests that can be seen or run" \
    "says 'run \`skali:tester\` on each pull request that changes a page, a command or the deployment'"
check_criterion "without a tester the developer chooses" \
    "says 'When there is no tester, say so and what was not tried, and let the developer choose'"
check_criterion "it does not implement or merge" \
    "says 'You do not implement slices, and you do not merge.'"
for f in $SKILL $COMMAND; do
    check_criterion "$f may not edit files, merge or create" \
        "! grep '^allowed-tools:' $f | grep -qE 'Edit|Write|gh pr merge|gh issue create'"
    check_criterion "$f may see and message the sessions" \
        "grep '^allowed-tools:' $f | grep -q 'ListAgents, SendMessage'"
done
check_criterion "the README lists the command" "grep -qF '| \`/skali:orchestrate\` |' README.md"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All orchestrate tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
