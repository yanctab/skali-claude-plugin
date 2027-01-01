#!/bin/bash

# Test: the issue-slicer copies the PRD's chosen design into the slices and
# marks only the screens it does not cover. It is prose, so these check what it
# tells Claude to do.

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
# the text of one step of the process, on one line
step() { awk -v h="### $1." 'index($0, h) == 1 {on=1; next} /^### / {on=0} on' "$SLICER" | tr -s '\n ' ' '; }

check_criterion "the draft pass reads the PRD's Chosen design" \
    "step 1 | grep -qF 'Read its \`## Chosen design\`, when it has one'"
check_criterion "the file pass puts the slice's part of the design in the body" \
    "step 6 | grep -qF 'add a section \`## Chosen design\` to the body, after the acceptance criteria, with the parts of' &&
     step 6 | grep -qF 'Leave this section out of every other body'"
check_criterion "the file pass reads the design again, as the breakdown does not carry it" \
    "step 6 | grep -qF 'run the command of step 1 again and copy from its \`## Chosen design\`'"
check_criterion "a UI slice whose screen the design covers gets no mark" \
    "step 3 | grep -qF '\`design copied\`: the chosen design covers its screen. It gets no mark.'"
check_criterion "only a screen that the design does not cover is marked" \
    "step 3 | grep -qF '\`design needed\`: the chosen design does not cover its screen, or only part of it, or the PRD has none. Mark it \`Design: needed\`'"
check_criterion "the breakdown shows design copied or needed per slice" \
    "step 3 | grep -qF 'Each such slice in the list shows \`design copied\` or \`design needed\`'"
check_criterion "a revision and the enrich pass keep that field right" \
    "step 4 | grep -qF 'A slice whose mark is removed no longer shows \`design needed\`, and a marked slice is never \`design copied\`' &&
     step 5 | grep -qF 'Keep each \`design copied\` and \`design needed\` as approved'"
check_criterion "the skill presents design copied or needed per slice" \
    "tr -s '\n ' ' ' < skills/prd-to-issues/SKILL.md | grep -qF 'layers touched, and \`design copied\` or \`design needed\` for a slice with a screen' &&
     tr -s '\n ' ' ' < skills/prd-to-issues/SKILL.md | grep -qF 'Say which slices have the design copied from the PRD'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All issue-slicer tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
