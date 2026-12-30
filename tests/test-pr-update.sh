#!/bin/bash

# Test: the docs and the agents that open and look after pull requests keep
# them current with skali-work. These are prose, so this checks what they tell
# Claude to do. The commands themselves: see test-skali-work.sh.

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
says() { tr -s '\n ' ' ' < "$1" | grep -qF -- "$2"; }

WORKER="skills/worker/SKILL.md"
CREATOR="agents/pr-creator.md"
COMMAND="commands/pr-creator.md"

for file in README.md "$WORKER" "$CREATOR"; do
    check_criterion "$file uses pr edit and pr comment --attach" \
        "says $file 'skali-work pr edit <url> --title' && says $file 'skali-work pr comment <url> --attach'"
done
check_criterion "a worker keeps the description current after a change" \
    "says $WORKER 'Keep the description current'"
check_criterion "pr-creator edits a pull request that is open already, and opens no second one" \
    "says $CREATOR 'open no second one'"
check_criterion "pr-creator may run both" \
    "grep -q '^tools: .*Bash(skali-work pr edit \*), Bash(skali-work pr comment \*)' $CREATOR"
check_criterion "/pr-creator passes on the open pull request and the files" \
    "says $COMMAND '**pr** — ' && says $COMMAND '**attach** — '"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All pull request update tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
