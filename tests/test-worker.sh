#!/bin/bash

# Test suite for the worker skill. The skill is prose, so these check what
# it tells Claude to do.

SKILL="skills/worker/SKILL.md"
COMMAND="commands/worker.md"
ORCHESTRATE="skills/orchestrate/SKILL.md"
ERRORS=0

check_criterion() {
    if eval "$2"; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        ERRORS=$((ERRORS + 1))
    fi
}

# a skill's text on one line, so that a phrase may wrap
says() { tr -s '\n ' ' ' < "${2:-$SKILL}" | grep -qF -- "$1"; }

check_criterion "the command includes the skill and passes on the session's name" \
    "grep -qF '$SKILL' $COMMAND && grep -qF '\$ARGUMENTS' $COMMAND"
check_criterion "Claude may invoke the command itself" \
    "! grep -q 'disable-model-invocation' $COMMAND"
check_criterion "a worker never picks work itself" "says 'You never pick work yourself.'"
check_criterion "a worker runs execute" "says 'Run \`skali:execute\` with the number you got and \`--draft\`.'"
check_criterion "the orchestrating session approves nothing for the developer" \
    "says 'It cannot approve anything for the developer'"
check_criterion "it calls gh only to wait for CI on GitHub" \
    "! tr -s '\n ' ' ' < $SKILL | grep -oE '\bgh (pr|issue) [a-z]+' | grep -vqx 'gh pr checks'"
check_criterion "it waits with one command, once a minute at most" \
    "says '\`gh pr checks <url> --watch --interval 60\`' && says 'Never write a loop or \`sleep\` of your own.'"
check_criterion "ci-monitor asks once a minute at most too" \
    "! grep -E 'gh (pr checks|run watch)' agents/ci-monitor.md | grep -vq -- '--interval 60' && ! grep -q 'Bash(sleep' agents/ci-monitor.md"
check_criterion "without CI it runs the check after each push" \
    "says 'When a draft is open, and after each push to it, run \`skali-work pr check <url>\`'"
check_criterion "it writes no result of its own" "says 'Never write such a result in another way.'"
check_criterion "it takes up a story that failed its test" "says '**A story that failed its test** comes back to you'"
check_criterion "a job is not finished while its pull request is open" \
    "says 'A job is not finished while its pull request is open'"
check_criterion "one job per worktree" \
    "says 'One job per worktree'"
check_criterion "a refused command is not reworded" \
    "says 'Never write the command another way so that the hook misses it'"
check_criterion "a force push is only to its own branch, with a lease" \
    "says 'push with \`--force-with-lease=<branch>:<old commit>\`. Never force-push another branch.'"
check_criterion "a second piece of work is recorded by the orchestrating session, which is told of each" \
    "says '\`skali-work session set <session> <story or PR> <story or PR>\`' &&
     says 'You do not write that record' && says 'name every one you have open'"
check_criterion "a worker may start before the orchestrating session" \
    "says 'Say that you wait for the orchestrating session.'"
check_criterion "the developer can follow it in its shell" \
    "says 'Say in a line or two when you start something'"
check_criterion "the orchestrating session looks for the workers when it starts" \
    "says 'write to each session in the list that has \"worker\", \"tester\" or \"designer\" in its name' $ORCHESTRATE"
check_criterion "it tells how to start a worker" \
    "says 'claude --name Skali-worker-1 \"/skali:worker\"' $ORCHESTRATE"
check_criterion "the README shows a shell for each session" \
    "grep -qF '\"/skali:orchestrate\"' README.md"
check_criterion "the README lists the command" "grep -qF '| \`/skali:worker [session]\` |' README.md"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All worker tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
