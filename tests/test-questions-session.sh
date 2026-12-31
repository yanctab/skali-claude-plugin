#!/bin/bash

# Test suite for the questions skill. The skill is prose, so these check what
# it tells Claude to do. The commands that list and record are tested in
# test-questions.sh.

SKILL="skills/questions/SKILL.md"
COMMAND="commands/questions.md"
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
# whether both the skill and the command allow a tool
allows() {
    grep '^allowed-tools:' $SKILL 2> /dev/null | grep -qF -- "$1" &&
        grep '^allowed-tools:' $COMMAND 2> /dev/null | grep -qF -- "$1"
}

# the start command: the prompt first, since --allowedTools takes every argument
# after it, then one rule for each Bash entry of the skill's allowed-tools
rules=$(grep '^allowed-tools:' $SKILL | grep -oE 'Bash\([^)]*\)' | sed "s/.*/'&'/" | tr '\n' ' ')
start="claude --name Skali-questions \"/skali:questions\" --allowedTools ${rules% }"
# whether a file gives exactly that command, which may be split with backslashes
starts_with_rules() {
    sed -e ':a' -e '/\\$/{N; s/ *\\\n */ /; ba' -e '}' "$1" |
        sed 's/^ *//' | grep -qxF -- "$start"
}

# --- it starts and reads the list ---
check_criterion "the command includes the skill and passes on the session's name" \
    "grep -qF '$SKILL' $COMMAND && grep -qF '\$ARGUMENTS' $COMMAND"
check_criterion "it may run question list" "allows 'Bash(skali-work question list)'"
check_criterion "it reads the list when it starts and whenever the developer comes back" \
    "says 'Run \`skali-work question list\` when you start, and again whenever the developer comes back to you'"

# --- a doorbell ---
check_criterion "on a doorbell it shows only a count with the ids" \
    "says 'On a doorbell, read the list again and show only a count with the ids' &&
     says '2 new: skali#79-Q1, skali#79-Q2'"
check_criterion "a question is shown only on next, one at a time" \
    "says 'Show a question only when the developer says \"next\", one at a time'"
check_criterion "short, with the options and the recommendation from the list" \
    "says 'Keep it short' && says 'the options and the recommendation of the one who asked, as \`question list\` gives them'"

# --- explaining ---
for what in 'question view *' 'pr view *' 'pr diff *' 'story view *'; do
    check_criterion "it may run $what" "allows 'Bash(skali-work $what)'"
done
for tool in Read Glob Grep; do
    check_criterion "it may use $tool" "allows ', $tool'"
done
check_criterion "it explains from the pull request, the story, the diff and the code" \
    "says 'When the developer asks, explain from the pull request, the story, the diff and the code'"
check_criterion "it says when its own view differs from the recommendation" \
    "says 'Say when your own view differs from the recommendation'"
check_criterion "it never answers for the developer" "says 'Never answer for the developer'"

# --- recording an answer ---
for what in 'Bash(skali-work question answer *)' ListAgents SendMessage; do
    check_criterion "it may use $what" "allows '$what'"
done
check_criterion "it records each answer at once" \
    "says 'Record each answer at once' &&
     says 'skali-work question answer <url> Q<n> --body-file /dev/stdin'"
check_criterion "only the developer's own answer is recorded" \
    "says 'Never record an answer that the developer did not give'"
check_criterion "in the developer's words, with the meaning, the date and a quote" \
    "says 'what the option chosen means, the date, and the developer'\''s words quoted'"
check_criterion "one message per answer, never a batch" \
    "says 'one message for each answer' && says 'never a batch'"
check_criterion "to the orchestrating session only, never to the one that asked" \
    "says 'to the orchestrating session only, never to the session that asked'"
check_criterion "it finds the orchestrating session by its name" \
    "says 'the one named in the argument, or else the one whose name says that it plans or orchestrates'"

# --- the id, and changing an answer ---
check_criterion "it takes an id in each form" \
    "says '\`<repo>#<number>-Q<n>\`' && says '\`<repo>#<number> Q<n>\`' && says '\`<repo>:#<number>:Q<n>\`'"
check_criterion "it reads the question before it records" \
    "says 'skali-work question view <repo>#<number>-Q<n>'"
check_criterion "an answered question gets the new answer with --change" \
    "says 'skali-work question answer <url> Q<n> --body-file /dev/stdin --change'"
check_criterion "a changed answer's text has no date, since the program writes it" \
    "says 'The program writes the date on the \`Changed:\` line, so write no date in the text of a changed answer'"
check_criterion "it reads the answer in force before it records the new one" \
    "says 'the answer in force is the last \`Changed:\` line, or else the \`Answer:\` line'"
check_criterion "the message says that the answer changed, and from what" \
    "says 'say in the message that the answer changed, and from what'"

# --- the message ---
check_criterion "the message is at most 5 lines: question, answer, how many are open" \
    "says 'at most 5 lines: the question, the answer in one line, and how many questions of that pull request or story are still open'"
check_criterion "it gives the message's shape" \
    "says 'skali#75 Q2 answered: keep them. PR #75 has 1 open question left.'"
check_criterion "it counts the open questions in the list" \
    "says 'the lines of \`skali-work question list\` that start with \`<repo>#<number> Q\`'"
check_criterion "without an orchestrator the developer is told, and nobody else" \
    "says 'the answer is recorded, but the orchestrator was not reached' && says 'Send it nowhere else'"

# --- it replaces /skali:answer ---
for gone in skills/answer commands/answer.md tests/test-answer.sh; do
    check_criterion "$gone is gone" "[ ! -e $gone ]"
done
check_criterion "no file of the plugin or the README names /skali:answer" \
    "! grep -rqE 'skali:answer|skills/answer' README.md commands skills agents hooks bin scripts"
check_criterion "the README gives no advice to name a session exactly orchestrator" \
    "! says 'claude --name orchestrator' README.md"
check_criterion "question answer --change stays" \
    "grep -qF 'question answer <url> Q<n> --body-file <f> [--change]' bin/skali-work"

# --- what the orchestrator does with a message ---
orchestrate=skills/orchestrate/SKILL.md
check_criterion "on the message, the orchestrator counts the open questions itself" \
    "says 'When a session tells you that a question is answered' $orchestrate &&
     says 'look in \`skali-work question list\`' $orchestrate"
check_criterion "it wakes the holding session once none is left open, with the answers" \
    "says 'When the pull request or story has no open question left, wake the session that holds it' $orchestrate &&
     says 'current work or next' $orchestrate && says 'with the answers' $orchestrate"
check_criterion "while questions remain it only notes the answer" \
    "says 'While questions remain, only note it' $orchestrate"
check_criterion "it names the questions session as the sender" \
    "says 'When a session tells you that a question is answered** (the questions session sends this)' $orchestrate"
check_criterion "an answer comes one per message, by id" \
    "says 'An answer comes one per message, by its id' $orchestrate"
check_criterion "it sends all the ids to the session that holds it" \
    "says 'send it all the ids' $orchestrate"
check_criterion "the orchestrator decides when the pull request is ready" \
    "says 'You still decide when the pull request is ready' $orchestrate"

# --- the doorbell of the sessions that add questions ---
for f in skills/worker/SKILL.md skills/designer/SKILL.md skills/orchestrate/SKILL.md; do
    check_criterion "$f rings a running questions session after question add" \
        "says 'send the id in one line to a session with \"questions\" in its ListAgents name' $f"
done
for f in skills/worker/SKILL.md skills/designer/SKILL.md; do
    check_criterion "$f writes to the orchestrator as today when none runs" \
        "says 'When none is running, write to the orchestrating session as today' $f"
done

# --- starting one, and answers given to the orchestrator ---
check_criterion "the orchestrator tells how to start one when questions are open and none runs" \
    "says 'When there are open questions and no session with \"questions\" in its name is running, tell the developer to start one' $orchestrate"
check_criterion "with the skill's own rules and no other" "starts_with_rules $orchestrate"
check_criterion "an answer given to the orchestrator is still recorded there" \
    "says 'When the developer answers one in this session, whoever asked it, record it with \`skali-work question answer' $orchestrate"

# --- open stays read-only ---
for f in skills/open/SKILL.md commands/open.md; do
    check_criterion "$f can still only read the questions" \
        "grep -qxF 'allowed-tools: Bash(skali-work question list), Bash(skali-work question view *)' $f"
done

# --- it only takes answers ---
tools='allowed-tools: Bash(skali-work question list), Bash(skali-work question view *), Bash(skali-work question answer *), Bash(skali-work pr view *), Bash(skali-work pr diff *), Bash(skali-work story view *), Read, Glob, Grep, ListAgents, SendMessage'
for f in $SKILL $COMMAND; do
    check_criterion "$f allows only these tools" "grep -qxF '$tools' $f"
done
check_criterion "it writes no files and files no issues or follow-ups" \
    "says 'Write no files' && says 'file no issues, stories or follow-ups'"

# --- it declares no model ---
for f in $SKILL $COMMAND; do
    check_criterion "$f declares no model" "[ -f $f ] && ! grep -qE '^(model|effort):' $f"
done

# --- the README ---
check_criterion "the README starts one with the skill's own rules and no other" \
    "starts_with_rules README.md"
check_criterion "the README says when it still asks for approval" \
    "says 'typed into a session that is open already, or a session resumed without the flag, still asks for approval' README.md"
check_criterion "the README lists the command" "grep -qF '| \`/skali:questions [session]\` |' README.md"
check_criterion "the README lists it among the skills that work on both services" \
    "says '\`designer\`, \`questions\` and \`review-pr\`' README.md"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All questions session tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
