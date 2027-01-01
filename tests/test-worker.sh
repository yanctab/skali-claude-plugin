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
check_criterion "without CI it runs the check when the draft is finished and after each push" \
    "says 'When your draft is finished, and after each push to it, run \`skali-work pr check <url>\`'"
check_criterion "it waits for no check turn" "says 'Do not wait for a check turn.'"
check_criterion "and does not run it again because main has changed" \
    "! says 'Run it again too when the orchestrating session says that \`main\` has changed'"
check_criterion "it knows that the check lock only queues checks in the same clone" \
    "says 'The check lock only queues checks in the same clone.'"
check_criterion "it writes no result of its own" "says 'Never write such a result in another way.'"
check_criterion "on Gitea it checks main after its pull request was merged" \
    "says 'When \`skali-wait-for-merge\` says that your pull request on Gitea is merged, run \`skali-work check main\` in that repo'"
check_criterion "it reports a failed main check as blocked, with the link to the commit" \
    "says 'When it fails, send the orchestrating session \"blocked\", with the link to the commit'"
check_criterion "it takes up a story that failed its test" "says '**A story that failed its test** comes back to you'"
check_criterion "a job is not finished while its pull request is open" \
    "says 'A job is not finished while its pull request is open'"
check_criterion "one job per worktree" \
    "says 'One job per worktree'"
check_criterion "a refused command is not reworded" \
    "says 'Never write the command another way so that the hook misses it'"
check_criterion "a force push is only to its own branch, with a lease" \
    "says 'push with \`--force-with-lease=<branch>:<old commit>\`. Never force-push another branch.'"
check_criterion "it rebases only on a conflict, so a draft only behind main goes to its check" \
    "says 'Rebase only then: a draft that is only behind \`main\` goes straight to its check.'"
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

check_criterion "it stops at a safe point when it is asked to stop" \
    "says '**When you are asked to stop**' && says 'Stop the tests you started'"
check_criterion "it pushes what is committed and leaves the rest in the worktree" \
    "says 'Push every commit of yours.' && says 'do not commit half-done work to make it fit'"
check_criterion "it writes where it stopped on the story or pull request" \
    "says 'headed \`## Stopped\`' && says 'skali-work story comment <number> --body-file <file>'"
check_criterion "a machine that is not ready is not a failed CI: it reports the machine and changes no code" \
    "says '\"the machine is not ready: <reason>\" and exits with 5' && says 'That is not \"CI has failed\": change no code, send the orchestrating session the reason'"
check_criterion "held checks mean wait" \
    "says '\"checks are held\" and exits with 4' && says 'That means wait' && says 'never run \`skali-work check release\` yourself'"
check_criterion "a stopped check is run again" \
    "says 'A check that shows \`stopped\` was cut off half-way: run it again, and change no code for it.'"
check_criterion "on winding down it finishes its running check and reports what it has open" \
    "says 'the day winds down: start nothing new. Finish your running check' &&
     says 'name every pull request and story you have open, and wait.'"
echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All worker tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
