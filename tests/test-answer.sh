#!/bin/bash

# Test suite for the answer skill. The skill is prose, so these check what it
# tells Claude to do. The command that records an answer is tested in
# test-questions.sh.

SKILL="skills/answer/SKILL.md"
COMMAND="commands/answer.md"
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
says() { tr -s '\n ' ' ' < "${2:-$SKILL}" 2> /dev/null | grep -qF -- "$1"; }

# --- it records the answer ---
check_criterion "the command includes the skill and passes on the id and the answer" \
    "[ -f $COMMAND ] && grep -qF '$SKILL' $COMMAND && grep -qF '\$ARGUMENTS' $COMMAND"
for f in $SKILL $COMMAND; do
    for what in 'answer *' 'view *' list; do
        check_criterion "$f may run question $what" "grep '^allowed-tools:' $f | grep -qF 'Bash(skali-work question $what)'"
    done
done
check_criterion "it takes the id in each form that open is called with" \
    "says '\`<repo>#<number>-Q<n>\`' && says '\`<repo>#<number> Q<n>\`' && says '\`<repo>:#<number>:Q<n>\`'"
check_criterion "it records the answer with question answer" \
    "says 'skali-work question answer <url> Q<n> --body-file /dev/stdin'"
check_criterion "only the developer's own answer is recorded" \
    "says 'Never record an answer that the developer did not give'"

# --- it tells the orchestrator ---
check_criterion "after recording, it sends the session named orchestrator one short message" \
    "says 'send the session named \`orchestrator\` one message of at most 5 lines'"
check_criterion "the message names the question, the answer and how many are still open" \
    "says 'the question, the answer in one line, and how many questions of that pull request or story are still open' &&
     says 'skali-work question list'"
for f in $SKILL $COMMAND; do
    check_criterion "$f can send a message, and cannot look up sessions" \
        "grep '^allowed-tools:' $f | grep -qw SendMessage && ! grep '^allowed-tools:' $f | grep -qw ListAgents"
done
check_criterion "it sends no message to any other session" \
    "says 'Send no message to any other session'"
check_criterion "without an orchestrator the answer stays, and the developer is told" \
    "says 'the answer is recorded, but the orchestrator was not reached'"

# --- what the orchestrator does with it ---
orchestrate=skills/orchestrate/SKILL.md
check_criterion "on the message, the orchestrator counts the open questions itself" \
    "says 'When a session tells you that a question is answered' $orchestrate &&
     says 'look in \`skali-work question list\`' $orchestrate"
check_criterion "it wakes the holding session once none is left open, with the answers" \
    "says 'When the pull request or story has no open question left, wake the session that holds it' $orchestrate &&
     says 'current work or next' $orchestrate && says 'with the answers' $orchestrate"
check_criterion "while questions remain it only notes the answer" \
    "says 'While questions remain, only note it' $orchestrate"

# --- open stays read-only ---
for f in skills/open/SKILL.md commands/open.md; do
    check_criterion "$f can still only read the questions" \
        "grep -qxF 'allowed-tools: Bash(skali-work question list), Bash(skali-work question view *)' $f"
done

# --- changing an answer ---
check_criterion "an answered question gets the new answer with --change" \
    "says 'skali-work question answer <url> Q<n> --body-file /dev/stdin --change'"
check_criterion "it reads the answer in force before it records the new one" \
    "says 'the answer in force is the last \`Changed:\` line, or else the \`Answer:\` line'"
check_criterion "the message says that the answer changed, and from what" \
    "says 'say in the message that the answer changed, and from what'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All answer tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
