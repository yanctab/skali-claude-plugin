#!/bin/bash

# Test suite for the orchestrate skill. The skill is prose, so these check
# what it tells Claude to do.

SKILL="skills/orchestrate/SKILL.md"
COMMAND="commands/orchestrate.md"
ERRORS=0

check_criterion() {
    if eval "$2"; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        ERRORS=$((ERRORS + 1))
    fi
}

# the skill's text on one line, so that a phrase may wrap
says() { tr -s '\n ' ' ' < "$SKILL" | grep -qF -- "$1"; }

check_criterion "the command includes the skill" "grep -qF '$SKILL' $COMMAND"
check_criterion "Claude may invoke the command itself" \
    "! grep -q 'disable-model-invocation' $COMMAND"
check_criterion "it reads the PRDs and the pull requests on GitHub and on Gitea" \
    "says '\`skali-work feature list\` for the open PRDs' && says '\`skali-work pr list\` for open pull requests'"
check_criterion "it does not check in a loop, and reads only what it needs" \
    "says 'Never check in a loop, on a timer or with \`sleep\`' && says 'read only that one.'"
check_criterion "it reads the slices of one PRD, never of all" "says 'never for all of them'"
check_criterion "it never calls gh, which a repo on Gitea refuses" "! grep -qE '\bgh (pr|issue)\b' $SKILL $COMMAND"
check_criterion "without CI the worker runs the check" \
    "says 'When \`checks\` is \`not-run\` or \`stopped\`, ask the worker to run it.'"
check_criterion "no new check after another merge, and no one draft at a time" \
    "says 'A check that passed stays passed when other pull requests are merged' &&
     ! says 'Do one draft at a time' && ! says 'outdated\`'"
check_criterion "drafts are checked and marked ready in parallel, per repo" \
    "says 'Drafts can be checked and marked ready in parallel' &&
     says 'Checks are per repo: nothing in one repo waits on another.' &&
     says 'was in practice applied across all repos'"
check_criterion "pr ready runs in a clone of the pull request's repo" \
    "says 'Run \`skali-work pr ready\` in a clone of the pull request'\\''s repo'"
check_criterion "a failing main is fixed or reverted before more drafts are ready" \
    "says 'When a worker reports the check of \`main\` failing, as \"blocked\", a fix or a revert comes before more drafts of that repo are marked ready.'"
check_criterion "it states the accepted risk and how a clash is caught" \
    "says 'Drafts marked ready in a batch can still clash, and that risk is accepted.' &&
     says 'merge button catches textual conflicts' &&
     says '\`main\`'\\''s own check after each merge' && says 'GitHub CI at sync catch semantic breakage'"
check_criterion "a story that failed goes back to the session that wrote it" \
    "says 'give it to the session that wrote the code, without a new issue'"
check_criterion "one PRD per session" "says 'One PRD per session, and one session per PRD.'"
check_criterion "a single issue may also go to a session" \
    "says 'A single issue may also go to a session'"
check_criterion "PRDs that change the same files do not run together" \
    "says 'Two PRDs that change the same files go after each other'"
check_criterion "it records every piece of work a session has open, also in another PRD" \
    "says '\`skali-work session set <session> <story or PR>... --next <story>...\`' &&
     says 'name each of them, also when they are of different PRDs' &&
     says 'to add or drop one, give the whole list again'"
check_criterion "the developer approves before the sessions are told" \
    "says 'After the developer'\''s yes, send each session one message'"
check_criterion "it passes on only what the developer approved" \
    "says 'Pass on only what the developer approved'"
check_criterion "the sessions execute a PRD each" \
    "says 'Ask it to run \`skali:execute\` with the number of its PRD.'"
check_criterion "the developer sees what each session works on" \
    "says 'The developer wants to know at any time what each session works on.' && says 'load \`skali:status\`'"
check_criterion "testers do not test before the merge" \
    "says 'Testers do not test before the merge.'"
check_criterion "the tester tries the deployed image in the test environment on the latest main" \
    "says 'the deployed image in the test environment, on the latest \`main\`'"
check_criterion "and only what the automated tests do not cover" \
    "says 'only what the automated tests do not cover'"
check_criterion "a fault found there becomes a new issue or a fix pull request" \
    "says 'becomes a new issue or a fix pull request'"
check_criterion "the tester's round comes once per PRD, before it is closed" \
    "says 'round comes once per PRD, when all its slices are merged and before the PRD is closed.'"
check_criterion "a PRD is closed only after that round" \
    "says 'can be closed after the tester'"
check_criterion "a session with an open pull request gets no new work" \
    "says 'Its work is not finished while one of its pull requests is open' && says 'Give it no new work until that pull request is merged or closed.'"
check_criterion "a fix goes to the session that wrote the code, in its own worktree" \
    "says 'A fix goes to the session that wrote the code, in its own worktree: ask that session first whether its worktree is free.'"
check_criterion "work that cannot wait goes to a free session" \
    "says 'Work that cannot wait goes to a session that is free, or it waits.'"
check_criterion "a fault found in a draft goes back by the same rule" \
    "says 'A fault found in a draft goes back the same way'"
check_criterion "a single issue gets no round of its own" \
    "says 'A single issue outside a PRD gets no round of its own'"
check_criterion "what only a person can check goes to the developer" \
    "says 'What only a person can check goes to the developer.'"
check_criterion "a version goes to production after a tester has tried it" \
    "says 'A version goes to production only after a tester has tried it.'"
check_criterion "it does not implement or merge" \
    "says 'You do not implement slices, and you do not merge.'"
check_criterion "it knows which stories need design work" \
    "says 'A story whose text has the line \`Design: needed\` needs design work'"
check_criterion "it looks for the line before it gives a story out" \
    "says 'read each story with \`skali-work story view\` before you give it out'"
check_criterion "it finds a designer session" \
    "says 'has \"worker\", \"tester\" or \"designer\" in its name' && says 'claude --name Skali-designer \"/skali:designer\"'"
check_criterion "the designer gets the story before any worker" \
    "says 'goes to a designer before any worker' && says 'run \`skali:designer\`'"
check_criterion "no worker takes it before the choice is in the story" \
    "says 'Until its body or a comment has \`## Chosen design\`, it goes to a designer before any worker, and no worker takes it, alone or as part of its PRD.'"
check_criterion "a designer gets one story at a time" "says 'Send a designer one story at a time'"
# the worker that runs a whole PRD stops there by itself
RUNNER="agents/issue-runner.md"
check_criterion "issue-runner refuses a story whose design is not chosen" \
    "tr -s '\n ' ' ' < $RUNNER | grep -qF 'the body has the line \`Design: needed\` but no \`## Chosen design\` section, and no comment is headed \`## Chosen design\`'"
check_criterion "issue-runner builds the chosen design" \
    "tr -s '\n ' ' ' < $RUNNER | grep -qF 'the newest comment headed \`## Chosen design\`, else the \`## Chosen design\` section in the body'"
for f in $SKILL $COMMAND; do
    check_criterion "$f may not edit files, merge or create" \
        "! grep '^allowed-tools:' $f | grep -qE 'Edit|Write|merge|create|story (move|pass|fail)|skali-work \*'"
    check_criterion "$f may see and message the sessions" \
        "grep '^allowed-tools:' $f | grep -q 'ListAgents, SendMessage'"
done
check_criterion "it winds the sessions down when the developer asks" \
    "says '## Winding down' && says 'When the developer wants to stop for the day or to restart the sessions'"
check_criterion "it sends each session one stop message and starts nothing new" \
    "says 'send each session one message: stop.' && says 'Give out no new work while you wind down.'"
check_criterion "it records each reply" \
    "says 'record it with \`skali-work session set\`, so that the record holds where each one stopped'"
check_criterion "it says when the desk can be closed, and not before" \
    "says 'run \`skali-desk --stop\`' && says 'Never close a session yourself.'"
# the "Winding down" section alone, on one line
winding() { sed -n '/^## Winding down/,$p' "$SKILL" | tr -s '\n ' ' '; }
# whether the first phrase stands in that section, before the second
before() { winding | grep -qF -- "$1" && winding | sed "s/$2.*//" | grep -qF -- "$1"; }
allowed() { for f in $SKILL $COMMAND; do grep '^allowed-tools:' $f | grep -qF -- "Bash($1)" || return 1; done; }
check_criterion "winding down holds the checks first, before the sessions are sent stop" \
    "before 'run \`skali-work check hold\` first' 'send each session one message: stop.' && allowed 'skali-work check hold'"
check_criterion "it waits for the running checks before it says the sessions can be closed" \
    "before 'run \`skali-work check wait\`' 'tell the developer that the sessions can be closed' && allowed 'skali-work check wait'"
check_criterion "winding down ends with writing down the handover" \
    "before '4. End with the handover' 'tell the developer that the sessions can be closed' &&
     winding | grep -qF 'skali-work handover set --body-file /dev/stdin' &&
     ! sed -n '/^4\. End with the handover/,\$p' $SKILL | tail -n +2 | grep -q '^[0-9]\. ' && allowed 'skali-work handover set *'"
check_criterion "after the restart it releases the hold" \
    "before 'After the restart, run \`skali-work check release\`' 'go through step 1' && allowed 'skali-work check release'"
check_criterion "after a restart it reads where the sessions stopped" \
    "says 'the comment headed \`## Stopped\`'"
check_criterion "the start of the day is covered by just up from the desk script" \
    "says 'The start of the day is covered by \`just up\`, which the desk script runs'"
check_criterion "at the start it reads the record and the handover first" \
    "says 'First read the record (\`skali-work session list\`) and the handover of the last day (\`skali-work handover view\`)' &&
     allowed 'skali-work handover view'"
check_criterion "at the start it asks each worker what it has open" \
    "says 'Then ask each worker what it has open'"
check_criterion "at the start one worker per repo checks main" \
    "says 'Have one worker per repo run \`skali-work check main\`'"
check_criterion "no work is handed out until the machine is ready" \
    "says 'Hand out no work until the machine is ready'"
readme() { tr -s '\n ' ' ' < README.md | grep -qF -- "$1"; }
check_criterion "the README describes the same check flow" \
    "readme 'Drafts are checked and marked ready in parallel, and checks are per repo' &&
     readme 'a fix or a revert comes before more drafts of that repo are marked ready' &&
     readme 'merge button catches textual conflicts' && readme 'GitHub CI at sync catch semantic breakage'"
check_criterion "the README lists the command" "grep -qF '| \`/skali:orchestrate\` |' README.md"
check_criterion "one bump pull request for all plugin merges since the last bump" \
    "says 'have one bump pull request opened for all plugin merges since the last bump'"
check_criterion "it says when to ask for the bump, and that it is for no story" \
    "says 'Ask for it when no plugin pull request that is ready waits to be merged' &&
     says 'The bump is for no story'"
check_criterion "after the merge the developer updates and reloads" \
    "says 'After its merge the developer runs \`just update\` in the marketplace folder and reloads the plugins'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All orchestrate tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
