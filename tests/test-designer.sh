#!/bin/bash

# Test suite for the designer skill. The skill is prose, so these check what
# it tells Claude to do.

SKILL="skills/designer/SKILL.md"
COMMAND="commands/designer.md"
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

check_criterion "the command includes the skill and passes on the session's name" \
    "grep -qF '$SKILL' $COMMAND && grep -qF '\$ARGUMENTS' $COMMAND"
check_criterion "Claude may invoke the command itself" \
    "! grep -q 'disable-model-invocation' $COMMAND"
for f in $SKILL $COMMAND; do
    check_criterion "$f may see and message the sessions" \
        "grep '^allowed-tools:' $f | grep -q 'ListAgents, SendMessage'"
    check_criterion "$f may publish a page, and cannot edit files in place" \
        "grep '^allowed-tools:' $f | grep -qw Artifact && ! grep '^allowed-tools:' $f | grep -qw Edit"
done
check_criterion "it finds the orchestrating session and says that it is free" \
    "says 'look for the orchestrating session with ListAgents' && says 'say that you are a free designer'"
check_criterion "it never picks a story itself, and takes one at a time" \
    "says 'You never pick a story yourself' && says 'one at a time'"
check_criterion "it does not start the story, so that a worker can" \
    "says 'Do not run \`skali-work story start\`'"
check_criterion "it loads frontend-design, unchanged" \
    "says 'Load the \`frontend-design:frontend-design\` skill with the Skill tool'"
check_criterion "it reads the kit catalogue, also in a variant repo" \
    "says '\`frontend/kit/README.md\`' && says '\`skali/frontend/kit/README.md\`'"
check_criterion "the prototypes are made only from kit components and theme role colours" \
    "says 'only from kit components and theme role colours'"
check_criterion "it makes two or three prototypes" "says 'two or three prototypes'"
check_criterion "on one private artifact page" \
    "says 'one artifact page' && says 'Leave it private'"
check_criterion "at several widths" "says '375, 768 and 1280 pixels'"
check_criterion "in light and dark" "says 'in light and in dark'"
check_criterion "it asks the developer to choose and waits" \
    "says 'Ask the developer to choose' && says 'Never choose for the developer'"
check_criterion "it writes the choice into the story" \
    "says '\`skali-work story comment <number> --body-file <file>\`' && says '## Chosen design'"
check_criterion "with screenshots attached" "says '--attach <screenshot>...'"
check_criterion "so that a worker can build it without asking again" \
    "says 'a worker can build it without asking again'"
check_criterion "it changes no code and opens no pull request" \
    "says 'Change no code in the repo, and do not commit, push or open a pull request.'"
check_criterion "the README lists the command" "grep -qF '| \`/skali:designer [session]\` |' README.md"
check_criterion "the README shows how to start one" \
    "grep -qF 'claude --name Skali-designer \"/skali:designer\"' README.md"

check_criterion "it stops at a safe point when it is asked to stop" \
    "says '**When you are asked to stop**' && says 'the page stays private, and its link stands in the question'"
echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All designer tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
