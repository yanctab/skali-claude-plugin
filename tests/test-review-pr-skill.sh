#!/bin/bash

# Test suite for the review-pr command, skill, and agent (issue #125)
# Validates static structure and content of the three files.

COMMAND_FILE="commands/review-pr.md"
SKILL_FILE="skills/review-pr/SKILL.md"
AGENT_FILE="agents/pr-reviewer.md"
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

# ── commands/review-pr.md structure ─────────────────────────────────────────

check_criterion "commands/review-pr.md exists" \
    "[ -f '$COMMAND_FILE' ]"

check_criterion "commands/review-pr.md has disable-model-invocation: true" \
    "grep -q 'disable-model-invocation: true' '$COMMAND_FILE'"

check_criterion "commands/review-pr.md allows Agent tool" \
    "grep -q 'Agent' '$COMMAND_FILE'"

check_criterion "it may only read the pull request, on GitHub or Gitea" \
    "! grep -hE '^(allowed-)?tools:' '$COMMAND_FILE' '$SKILL_FILE' '$AGENT_FILE' | grep -vqF 'Bash(skali-work pr view *), Bash(skali-work pr diff *)' && ! grep -qE '\bgh (pr|\*)' '$COMMAND_FILE' '$SKILL_FILE' '$AGENT_FILE'"

check_criterion "commands/review-pr.md includes skills/review-pr/SKILL.md" \
    "grep -q 'skills/review-pr/SKILL.md' '$COMMAND_FILE'"

# ── skills/review-pr/SKILL.md structure ─────────────────────────────────────

check_criterion "skills/review-pr/SKILL.md exists" \
    "[ -f '$SKILL_FILE' ]"

check_criterion "skills/review-pr/SKILL.md has disable-model-invocation: true" \
    "grep -q 'disable-model-invocation: true' '$SKILL_FILE'"

# AC5: skill stops with error message if no PR URL argument provided
check_criterion "skills/review-pr/SKILL.md guards against missing PR URL" \
    "grep -qi 'no.*argument\|missing.*url\|require.*url\|no.*url\|url.*required\|pr url' '$SKILL_FILE'"

# AC1: skill dispatches pr-reviewer agent
check_criterion "skills/review-pr/SKILL.md dispatches pr-reviewer agent" \
    "grep -q 'pr-reviewer' '$SKILL_FILE'"

# AC1: skill relays verdict back to the developer
check_criterion "skills/review-pr/SKILL.md relays verdict" \
    "grep -qi 'verdict\|approved\|needs-fix\|halt' '$SKILL_FILE'"

# ── agents/pr-reviewer.md verdict mapping ───────────────────────────────────

check_criterion "agents/pr-reviewer.md exists" \
    "[ -f '$AGENT_FILE' ]"

# AC2: nit-only or no findings → approved
check_criterion "agents/pr-reviewer.md maps nit-only findings to approved" \
    "grep -qi 'nit.*approved\|approved.*nit\|no findings.*approved\|nit.*approved\|only nit' '$AGENT_FILE'"

# AC3: important finding → needs-fix with findings verbatim
check_criterion "agents/pr-reviewer.md maps important findings to needs-fix" \
    "grep -qi 'important.*needs-fix\|needs-fix.*important\|important.*severity' '$AGENT_FILE'"

check_criterion "agents/pr-reviewer.md includes findings verbatim in needs-fix output" \
    "grep -qi 'verbatim\|findings' '$AGENT_FILE'"

# AC4: failed run → halt
check_criterion "agents/pr-reviewer.md maps failure to halt" \
    "grep -qi 'fail.*halt\|halt.*fail\|halt' '$AGENT_FILE'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All review-pr skill tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
