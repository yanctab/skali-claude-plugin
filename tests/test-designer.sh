#!/bin/bash

# Test suite for the designer skill. The skill is prose, so these check what
# it tells Claude to do.

SKILL="skills/designer/SKILL.md"
METHOD="skills/designer/prototypes.md"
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

# a file's text on one line, so that a phrase may wrap
in_file() { tr -s '\n ' ' ' < "$1" | grep -qF -- "$2"; }
says() { in_file "$SKILL" "$1"; }
method() { in_file "$METHOD" "$1"; }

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
    "method 'Load the \`frontend-design:frontend-design\` skill with the Skill tool'"
check_criterion "it reads the kit catalogue, also in a variant repo" \
    "method '\`frontend/kit/README.md\`' && method '\`skali/frontend/kit/README.md\`'"
check_criterion "it reads DESIGN.md and the theme" "method '\`DESIGN.md\`' && method 'theme.ts'"
check_criterion "the prototypes are made only from kit components and theme role colours" \
    "method 'only from kit components and theme role colours'"
check_criterion "it makes two or three prototypes that differ in layout" \
    "method 'two or three prototypes that differ in layout'"
check_criterion "a prototype session may start with one rough option" \
    "method 'A prototype session may start with one rough option while the idea is unclear' && method '2–3 options once the question is about layout'"
check_criterion "on one private artifact page" \
    "method 'one artifact page' && method 'Leave it private'"
check_criterion "at several widths, with container queries" \
    "method '375, 768 and 1280 pixels' && method '\`@container\`'"
check_criterion "in light and dark" "method 'in light and in dark'"
check_criterion "it checks screenshots before it shows the page" \
    "method 'Before you show the page, take screenshots'"
check_criterion "it asks the developer to choose and waits" \
    "method 'Ask the developer to choose' && method 'Never choose for the developer'"
check_criterion "the skill points to the method for steps 3 and 4, and the command includes it" \
    "says '\`skills/designer/prototypes.md\`' && says '\`\${CLAUDE_PLUGIN_ROOT}/skills/designer/prototypes.md\`' && grep -qxF '@\${CLAUDE_PLUGIN_ROOT}/$METHOD' $COMMAND"
check_criterion "the skill no longer holds the method text" \
    "! says 'frontend-design:frontend-design' && ! says '375, 768' && ! says 'kit catalogue,'"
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
