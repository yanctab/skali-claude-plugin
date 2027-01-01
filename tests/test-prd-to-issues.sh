#!/bin/bash

# Test suite for the design marks of a breakdown: the issue-slicer proposes
# `Design: needed`, and the developer confirms it in prd-to-issues. Both are
# prose, so these check what they tell Claude to do.

SKILL="skills/prd-to-issues/SKILL.md"
SLICER="agents/issue-slicer.md"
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

check_criterion "the draft looks at the design of each slice that changes an interface" \
    "says $SLICER 'for each story or bug slice that makes or changes a user interface'"
check_criterion "the draft says where the developer reviews it which slices are marked" \
    "says $SLICER 'Below the list, name the slices marked \`Design: needed\`'"

check_criterion "the skill shows the mark of each slice" \
    "says $SKILL 'blocked-by, user stories covered, layers touched, and \`design copied\` or \`design needed\`'"
check_criterion "the developer confirms or removes each mark" \
    "says $SKILL 'confirm or remove the mark of each slice'"
check_criterion "only the confirmed marks are filed" \
    "says $SKILL 'Only the marks that the developer confirmed are filed'"
check_criterion "a revision applies the developer's answer on the marks" \
    "says $SLICER 'confirm or remove \`Design: needed\` marks'"
check_criterion "the enrich pass adds no mark that the developer has not seen" \
    "says $SLICER 'Keep the \`Design: needed\` marks exactly as approved'"

check_criterion "a marked story is filed with the line on its own" \
    "says $SLICER 'For a slice with a confirmed mark, add the line \`Design: needed\` to the body, under What to build, on a line of its own'"
check_criterion "a story without a confirmed mark is filed without the line" \
    "says $SLICER 'Leave the line out of every other body'"

check_criterion "the README says which slices are marked, and who confirms it" \
    "says README.md 'proposes the line \`Design: needed\` for each slice whose screen the chosen design does not cover' && says README.md 'you confirm or remove each mark'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All prd-to-issues tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
