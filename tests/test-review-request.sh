#!/bin/bash

# Test: the maintainer is asked for a review on each pull request that is
# ready, since a pull request of the agents' account is not in their own list.
# A draft gets no reviewer until the orchestrating session marks it ready. The
# skills are prose, so these check what they tell Claude to do.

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

ORCHESTRATE="skills/orchestrate/SKILL.md"
CREATOR="agents/pr-creator.md"

# the orchestrating session, when it marks one ready
check_criterion "orchestrate asks the maintainer for a review when it marks one ready" \
    "says $ORCHESTRATE 'gh pr edit <n> --add-reviewer <name>' && says $ORCHESTRATE 'run \`skali-maintainer\`'"
for f in $ORCHESTRATE commands/orchestrate.md; do
    check_criterion "$f may run skali-maintainer and add a reviewer" \
        "grep '^allowed-tools:' $f | grep -qF 'Bash(skali-maintainer)' && grep '^allowed-tools:' $f | grep -qF 'Bash(gh pr edit * --add-reviewer *)'"
done

# pr-creator, for a pull request that is not a draft: skali-work asks, see
# test-skali-work.sh
check_criterion "pr-creator opens it with skali-work, which asks for the review" \
    "says $CREATOR 'skali-work pr create' && says $CREATOR '\`skali-work\` asks the maintainer for a review'"
check_criterion "and none for a draft" \
    "says $CREATOR 'A draft gets no reviewer'"
check_criterion "pr-creator says why there is no reviewer" \
    "says $CREATOR 'why no reviewer was added'"

# when it cannot be done
for f in $ORCHESTRATE; do
    check_criterion "$f goes on without a reviewer when no name is stored, and says so" \
        "says $f 'no maintainer name is set' && says $f 'go on without a reviewer'"
    check_criterion "$f goes on without one when the maintainer opened it" \
        "says $f 'opened by the maintainer'"
done

check_criterion "the README says that the maintainer is asked for a review" \
    "says README.md 'the maintainer is asked for a review'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All review request tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
