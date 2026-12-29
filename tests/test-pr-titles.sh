#!/bin/bash

# Test: a pull request's title is a Conventional Commit, since it is
# squash-merged and its title becomes the commit subject on main. The skills
# are prose, so these check what they tell Claude to do, at each place that
# makes a title. bin/skali-work refuses another title: see test-skali-work.sh.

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

CREATOR="agents/pr-creator.md"
RUNNER="agents/issue-runner.md"
COMMAND="commands/pr-creator.md"
WORKER="skills/worker/SKILL.md"

check_criterion "pr-creator gives the title the form of a Conventional Commit" \
    "says $CREATOR 'The title becomes the commit subject on \`main\`' && says $CREATOR '\`<type>(<scope>): <summary>\`'"
check_criterion "a title is at most 65 characters, so that the subject with \" (#N)\" stays within 72" \
    "says $CREATOR 'at most 65 characters' && says $RUNNER 'at most 65 characters' && says $COMMAND 'at most 65 characters'"
check_criterion "and makes one from a story's title" \
    "says $CREATOR 'When the title you were given has another form, such as a story'\''s title'"
check_criterion "issue-runner passes a Conventional Commit title, not the story's title" \
    "says $RUNNER 'title \"<type>(<scope>): <summary>\"' && ! says $RUNNER 'title \"<issue title>\"'"
check_criterion "the type comes from the change" \
    "says $RUNNER 'Type: from what the change does'"
check_criterion "the story stays linked through the body" \
    "says $RUNNER 'the story stays linked through the line that \`skali-work\` adds to the body'"
check_criterion "/pr-creator derives a Conventional Commit title" \
    "says $COMMAND 'a Conventional Commit subject'"
check_criterion "a worker's own pull request gets one too" \
    "says $WORKER 'with a Conventional Commit title'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All pull request title tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
