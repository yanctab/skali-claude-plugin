#!/bin/bash

# Test: sessions are told to use the plugin's agents, also outside /execute
# and when they finish work that an agent left behind. A session always sees
# the agents' descriptions, so the rule is there.

ERRORS=0

check_criterion() {
    if eval "$2"; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        ERRORS=$((ERRORS + 1))
    fi
}

description() { grep -m1 '^description:' "agents/$1.md"; }
# a file's text on one line, so that a phrase may wrap
text() { tr -s '\n ' ' ' < "$1"; }

for agent in test-runner lint-checker pr-creator; do
    check_criterion "$agent: also for work that an agent left behind" \
        "description $agent | grep -qF 'finish work that another agent left behind'"
done
check_criterion "issue-runner: also without /execute" \
    "description issue-runner | grep -qF 'also when no one typed /execute'"
check_criterion "issue-runner: says that it loads the frontend-design skill" \
    "description issue-runner | grep -qF 'it loads the frontend-design skill itself'"
check_criterion "no description has a ': ', which would break the YAML header" \
    "! sed -n 's/^description: //p' agents/*.md | grep -q ': '"
check_criterion "execute: frontend work goes to issue-runner" \
    "text skills/execute/SKILL.md | grep -qF 'Frontend work is no reason to do the issue in this session'"
check_criterion "execute: the developer can ask for the issue in the session" \
    "text skills/execute/SKILL.md | grep -qF 'in this session instead when the developer asks for that'"
for agent in issue-runner test-runner lint-checker pr-creator; do
    check_criterion "$agent: the rule is for skali repos only" \
        "description $agent | grep -qi 'in a skali repo'"
done
check_criterion "issue-runner: a small fix does not need it" \
    "description issue-runner | grep -qF 'not needed for a small fix'"
check_criterion "init-variant: a new repo's AGENTS.md has the rule" \
    "grep -qF 'skali:issue-runner' skills/init-variant/SKILL.md && grep -qF 'skali:pr-creator' skills/init-variant/SKILL.md"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All use-agents tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
