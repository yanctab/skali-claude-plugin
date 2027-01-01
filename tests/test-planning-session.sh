#!/bin/bash

# Test suite for planning-session skill
# Validates that the skill meets all acceptance criteria

SKILL_FILE="skills/planning-session/SKILL.md"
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

# a file's text on one line, so that a phrase may wrap
says() { tr -s '\n ' ' ' < $SKILL_FILE | grep -qF -- "$1"; }

# Criterion 1: asks in rounds, the whole frontier at once
check_criterion "asks in rounds, every question on the frontier at once" \
    "says 'Work the design tree in rounds' && says 'The frontier is every decision whose prerequisites are settled' && says 'Ask the whole frontier in one round'"
check_criterion "no longer asks one question at a time" \
    "! grep -qi 'one at a time\|question at a time' '$SKILL_FILE'"
check_criterion "numbers each question and recommends an answer that yes accepts" \
    "says 'Number each question' && says 'recommended answer' && says '\"yes\" accepts'"
check_criterion "sub-agents find the facts in the background" \
    "says 'sub-agent in the background' && says 'ask the rest of the frontier now'"
check_criterion "is done when the frontier is empty" "says 'done when the frontier is empty'"
check_criterion "does not load the grilling plugin" \
    "! grep -qiF 'mattpocock' $SKILL_FILE commands/planning-session.md"

# Criterion 2: codebase scan before each question; answers itself if codebase evidence suffices
check_criterion "scans codebase before each question and self-answers when evidence exists" \
    "grep -qi 'read\|glob\|grep' '$SKILL_FILE' && grep -qi 'codebase\|scan' '$SKILL_FILE' && grep -qi 'answer.*itself\|without asking\|codebase.*alone\|codebase.*evidence\|instead of asking' '$SKILL_FILE'"

# Criterion 3: each question is accompanied by the skill's recommended answer
check_criterion "each question is accompanied by a recommended answer" \
    "grep -qi 'recommended answer\|recommend.*answer\|suggested answer' '$SKILL_FILE'"

# Criterion 4: decisions are resolved in dependency order
check_criterion "resolves decisions in dependency order" \
    "grep -qi 'dependency\|depend\|decision tree\|design tree' '$SKILL_FILE'"

# Criterion 5: skill has a clear completion signal — all branches resolved before PRD assembly
check_criterion "defines completion signal before PRD assembly" \
    "grep -qi 'all branches\|branches are resolved\|exit criteria\|wrap.up\|once.*resolved\|once all' '$SKILL_FILE'"

# Criterion 6: PRD structure references the canonical template file
TEMPLATE_FILE=".claude/prd-template.md"
check_criterion "PRD structure delegated to canonical template file" \
    "grep -qi 'prd-template' '$SKILL_FILE' && grep -qi 'Problem Statement' '$TEMPLATE_FILE' && grep -qi 'Further Notes' '$TEMPLATE_FILE'"

# Criterion 7: PRD draft is written to ./prd.md in the working directory
check_criterion "writes the PRD draft to ./prd.md" \
    "grep -q '\./prd\.md\|prd\.md' '$SKILL_FILE'"

# Criterion 8: after writing ./prd.md, hands off to new-prd skill in file-mode with ./prd.md as argument
check_criterion "hands off to new-prd in file-mode passing ./prd.md as argument" \
    "grep -qi 'new-prd' '$SKILL_FILE' && grep -qi 'file.mode\|file mode' '$SKILL_FILE' && grep -qi 'prd\.md.*argument\|argument.*prd\.md\|pass.*prd\.md\|prd\.md.*as argument' '$SKILL_FILE'"

# Criterion 9: goes on to the slices itself, and the developer approves them
check_criterion "goes on to prd-to-issues with the Skill tool" \
    "grep -q 'skali:prd-to-issues.*Skill tool' '$SKILL_FILE' && grep -q 'only after the developer approves' '$SKILL_FILE'"
check_criterion "prd-to-issues still waits for the developer's approval" \
    "grep -q 'explicitly approves' skills/prd-to-issues/SKILL.md"
for f in "$SKILL_FILE" commands/planning-session.md; do
    check_criterion "$f allows the Skill tool" "grep '^allowed-tools:' $f | grep -qw Skill"
done
for c in new-prd prd-to-issues; do
    check_criterion "Claude may invoke the command $c itself" \
        "! grep -q 'disable-model-invocation' commands/$c.md"
done

check_criterion "writes a Test plan of numbered scenarios in ./prd.md" \
    "says 'Give \`./prd.md\` a \`## Test plan\` of numbered scenarios' && says '\`### T1 — <name>\`'"
check_criterion "each scenario has its stories, steps and what a person should see" \
    "says 'the stories it covers' && says 'the steps' && says 'what a person should see'"
check_criterion "each scenario ends in a Runs line" \
    "says 'ends in the line \`Runs: tester\`' && says '\`Runs: by hand\`'"

check_criterion "stops on ./prd.md with its path, a summary and the assumptions" \
    "says 'Then stop on \`./prd.md\`' && says 'its path' && says 'a short summary' && says 'the user stories, whether it has a chosen design, and the scenarios and who runs each' && says 'what you assumed without asking'"
check_criterion "files and slices only after the developer's yes" \
    "says \"Only after the developer's yes, invoke the \\\`skali:new-prd\\\` skill\" && says 'Never answer for them'"
check_criterion "the command says it stops before filing" \
    "grep '^description:' commands/planning-session.md | grep -q 'files nothing before the developer.s yes'"
check_criterion "the README says it stops before filing" \
    "tr -s '\n ' ' ' < README.md | grep -qF 'stops on \`./prd.md\`' && grep '^| \`/skali:planning-session' README.md | grep -q 'on your yes'"

check_criterion "takes an optional brief path as argument" \
    "says 'The argument is optional' && says 'the path of a brief, such as \`./prototype.md\`'"

check_criterion "reads the brief and does not ask what its Decisions settle" \
    "says 'read it first' && says 'Its \`## Decisions\` are settled: do not ask them again'"
check_criterion "puts the brief's Open questions in the first round" \
    "says 'Put its \`## Open questions\` in the first round'"
check_criterion "asks only about the open questions and what the brief does not cover" \
    "says 'ask only about those and what the brief does not cover'"

check_criterion "copies the brief's Chosen design into the PRD" \
    "says \"Copy the brief's \\\`## Chosen design\\\` into \\\`./prd.md\\\` under \\\`## Chosen design\\\`\""
check_criterion "leaves the section out without a brief or a design" \
    "says 'Without a brief, or a brief without a design, leave that section out, heading and all'"

check_criterion "the command shows the optional brief argument" \
    "grep -qF 'argument-hint: \"[./prototype.md]\"' commands/planning-session.md"
check_criterion "the command passes the argument on" \
    "grep -qF '\$ARGUMENTS' commands/planning-session.md"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
