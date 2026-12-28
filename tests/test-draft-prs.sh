#!/bin/bash

# Test: a worker's pull request is a draft until the orchestrating session has
# checked it, and the pull request of a person who works alone is not one. The
# skills are prose, so these check what they tell Claude to do, at each step on
# the way from the worker to gh pr create.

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
EXECUTE="skills/execute/SKILL.md"
LOOP="agents/loop-orchestrator.md"
RUNNER="agents/issue-runner.md"
CREATOR="agents/pr-creator.md"
ORCHESTRATE="skills/orchestrate/SKILL.md"

# the way of --draft
check_criterion "the worker starts execute with --draft" \
    "says $WORKER 'Run \`skali:execute\` with the number you got and \`--draft\`.'"
check_criterion "execute passes --draft to the loop, each time" \
    "says $EXECUTE 'Pass \`--draft\` on to it, every time you invoke it'"
check_criterion "execute passes --draft to issue-runner and pr-creator" \
    "says $EXECUTE 'Pass \`--draft\` on to it when you were given it, and to \`pr-creator\` below.'"
check_criterion "the loop passes --draft to issue-runner, each time" \
    "says $LOOP '\`--draft\`, when you were given it, also when you dispatch a slice once more'"
check_criterion "issue-runner passes --draft to pr-creator" \
    "says $RUNNER 'If the caller gave you \`--draft\`, pass it on to the pr-creator agent.'"
check_criterion "pr-creator opens a draft when it is given --draft" \
    "says $CREATOR 'Add \`--draft\` when you were given \`--draft\`.'"
check_criterion "and an ordinary pull request without it" \
    "grep -q '^skali-work pr create --title' $CREATOR"
check_criterion "it does not open an ordinary one when GitHub refuses the draft" \
    "says $CREATOR 'do not open the pull request without \`--draft\` instead'"
check_criterion "the pr-creator command takes --draft too, and keeps it out of the title" \
    "says commands/pr-creator.md '\`--draft\` is not part of the title'"

# who marks it ready
check_criterion "a worker never marks a pull request ready" \
    "says $WORKER 'You never mark it ready'"
check_criterion "it turns one back before it pushes more" \
    "says $WORKER '\`skali-work pr draft <url>\`' && says $WORKER 'Before you push anything more'"
check_criterion "execute does not ask for the merge of a draft" \
    "says $EXECUTE 'With \`--draft\`, do not ask the developer to merge'"
for f in $ORCHESTRATE commands/orchestrate.md; do
    check_criterion "$f may mark a pull request ready" \
        "grep '^allowed-tools:' $f | grep -qF 'Bash(skali-work pr ready *)'"
done
check_criterion "no agent on the way is told to mark it ready" \
    "! grep -qE '(gh|skali-work) pr ready' $EXECUTE $LOOP $RUNNER $CREATOR"
for condition in 'CI is green on the newest commit' 'there are no conflicts' \
    'no question to the developer is open'; do
    check_criterion "it is marked ready only when: $condition" "says $ORCHESTRATE '$condition'"
done
check_criterion "and that is enough: nobody tests it before the merge" \
    "says $ORCHESTRATE 'That is enough: nobody tests it before the merge.' && ! says $ORCHESTRATE 'a tester has tried what can be seen or run'"
check_criterion "the developer still hears what was not verified" \
    "says $ORCHESTRATE 'and what was not verified'"
check_criterion "a worker's draft does not wait for a test" \
    "! says $WORKER 'before it is tested' && ! says $EXECUTE 'until it has been tested' && ! says $EXECUTE 'when it has been tested'"
check_criterion "a worker still reports what was not verified" \
    "says $WORKER 'what was not verified'"
check_criterion "the developer hears of it only then" \
    "says $ORCHESTRATE 'Only then tell the developer that it is ready to merge'"
check_criterion "the README says that a worker's pull request is a draft until CI is green" \
    "says README.md 'a draft until CI is green' && ! says README.md 'a draft until it is tested'"
check_criterion "the README says that testers try it after the merge" \
    "says README.md 'Testers do not test before the merge'"
check_criterion "and names --draft for execute and pr-creator" \
    "grep -qF '/skali:execute <issue> [--draft]' README.md && grep -qF '/skali:pr-creator [--draft]' README.md"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All draft pull request tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
