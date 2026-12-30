#!/bin/bash

# Test: the issue-runner asks the design questions before it builds, and the
# sessions above it report that stop and wait. All of it is prose, so these
# check what it tells Claude to do.

RUNNER="agents/issue-runner.md"
ERRORS=0

check_criterion() {
    if eval "$2"; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        ERRORS=$((ERRORS + 1))
    fi
}

# the text of a file on one line, so that a phrase may wrap
says() { tr -s '\n ' ' ' < "$1" | grep -qF -- "$2"; }
line_of() { grep -nF -- "$1" "$RUNNER" | head -1 | cut -d: -f1; }
STEP='### Step 2a — Ask the design questions'

check_criterion "issue-runner lists the open choices before it takes the story or writes a test" \
    "[ -n \"\$(line_of '$STEP')\" ] && [ \"\$(line_of '$STEP')\" -lt \"\$(line_of '### Step 3 — Branch')\" ] &&
     says $RUNNER 'Before any test, read the story and list the choices its acceptance criteria leave open'"

check_criterion "a choice that changes what gets built becomes a question on the story" \
    "says $RUNNER 'would change what gets built' && says $RUNNER 'skali-work question add <story URL>' &&
     says $RUNNER 'the lines \`Context:\`, \`Options: ... Recommended: ...\` and \`Question:\`'"
check_criterion "then it builds nothing, stops and reports the ids" \
    "says $RUNNER 'build nothing: do not take the story, make no branch and write no test or code' &&
     says $RUNNER 'Stop and report the id of each question'"

check_criterion "a small choice is built on the best guess and asked in the pull request" \
    "says $RUNNER 'Build a small choice on your best guess' &&
     says $RUNNER 'ask about it in the \`## Questions\` section of the pull request'"

check_criterion "a new run builds on the answers on the story" \
    "says $RUNNER 'A question under \`## Questions\` whose heading says \`(answered)\` is settled' &&
     says $RUNNER 'build what its \`Answer:\` line says'"
check_criterion "while one is still open it stops again, and adds it no second time" \
    "says $RUNNER 'While one has no \`(answered)\`, build nothing: report its id and add no second copy'"

EXECUTE="skills/execute/SKILL.md"
WORKER="skills/worker/SKILL.md"
LOOP="agents/loop-orchestrator.md"
check_criterion "execute reports the stop with the ids to the orchestrating session, and waits" \
    "says $EXECUTE 'stopped with questions' && says $EXECUTE 'send the orchestrating session a short message with the ids' &&
     says $EXECUTE 'Do not finish its branch or open a pull request' && says $EXECUTE 'wait until they are answered'"
check_criterion "a PRD run goes on with the other ready slices, also with --no-wait" \
    "says $LOOP 'go on with the other ready slices, also with \`--no-wait\`' &&
     says $LOOP 'Never dispatch a slice that depends on it, directly or through others' &&
     ! says $LOOP 'stop the loop'"
check_criterion "it stops when no ready slice is left, and names the stopped stories and their ids" \
    "says $LOOP 'Stop only when no ready slice is left' &&
     says $LOOP '\`Waiting for answers: #<n> <ids>, ...\`' &&
     says $LOOP 'above the closing line when another one ends the report'"
check_criterion "execute passes on the stopped stories of a PRD run, and still waits for the merge" \
    "says $EXECUTE '\`Waiting for answers: #<n> <ids>, ...\`' &&
     says $EXECUTE 'also when it is not the last line' &&
     says $EXECUTE 'start the wait for the merge before you end your turn'"
check_criterion "the worker reports it with the ids, and waits" \
    "says $WORKER 'stopped with questions before building' && says $WORKER 'send the orchestrating session the ids' &&
     says $WORKER 'A PRD run goes on with the other ready slices; wait when none is left' &&
     says $WORKER 'run \`skali:execute\` again with the number you were given'"

ORCHESTRATE="skills/orchestrate/SKILL.md"
check_criterion "orchestrate sends an answered story back to its worker" \
    "says $ORCHESTRATE 'A story that stopped with questions before building' &&
     says $ORCHESTRATE 'send the story back to its worker'"
check_criterion "orchestrate gives it to another free worker when its own is no longer listed" \
    "says $ORCHESTRATE 'When its worker is no longer listed by then' &&
     says $ORCHESTRATE 'ListAgents does not name it, or \`skali-work session list\` shows it as \`gone\`' &&
     says $ORCHESTRATE 'give the story to another free worker instead' &&
     says $ORCHESTRATE 'ask it to run \`skali:execute\` on that story'"
check_criterion "the new worker builds on the story's open draft and its branch, and opens no second" \
    "says $ORCHESTRATE 'When the story has an open draft pull request' &&
     says $ORCHESTRATE 'builds on that pull request and its branch, and opens no second one' &&
     says $ORCHESTRATE 'the branch is one to finish' &&
     says $ORCHESTRATE 'the one on \`origin\` at the \`commit\` that \`skali-work pr view <url>\` shows' &&
     says $ORCHESTRATE 'ask the developer to remove that worktree first'"
check_criterion "the worker continues a handed-over branch as its own, and touches no other" \
    "says $WORKER 'A branch that the orchestrating session hands over to you to finish, continue as your own' &&
     says $WORKER 'Otherwise never touch the branches and worktrees of another session'"
check_criterion "execute does the same, and passes the branch and its draft to issue-runner" \
    "says $EXECUTE 'A branch that the orchestrating session hands over to you to finish, continue as your own' &&
     says $EXECUTE 'Otherwise never touch the branches of another session' &&
     says $EXECUTE 'pass the branch and the link of its draft on to \`issue-runner\`'"
check_criterion "issue-runner builds on the answers for a handed-over branch too" \
    "says $RUNNER 'A branch handed over from another session is not built yet: do this step for it too'"
check_criterion "issue-runner carries on a handed-over branch, and opens no second pull request" \
    "says $RUNNER 'do not take the story and make no new branch' &&
     says $RUNNER 'git pull --ff-only origin <branch>' &&
     says $RUNNER 'give the pr-creator agent the link of its draft as **pr**'"

SLICER="agents/issue-slicer.md"
check_criterion "the slicer writes what it already sees into To decide first" \
    "says $SLICER '**To decide first**' && says $SLICER 'add a section \`## To decide first\`, under What to build' &&
     says $SLICER 'Leave the section out of every other body'"

check_criterion "the README describes the questions before building, and To decide first" \
    "says README.md '**It asks the design questions before it builds.**' && says README.md 'would change what gets built' &&
     says README.md 'answered, a new run builds on the answers' && says README.md '\`## To decide first\`'"
check_criterion "the README says a PRD run goes on, and who sends the story back" \
    "says README.md 'a PRD run goes on with the other ready slices' &&
     says README.md 'sends the story back to its worker'"
check_criterion "the README says who gets the story when its worker has gone" \
    "says README.md 'When that worker is no longer listed, it gives the story to another free worker' &&
     says README.md 'builds on the open draft pull request of the story and its branch when there is one, and opens no second one'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All design-question tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
