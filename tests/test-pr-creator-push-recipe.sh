#!/bin/bash

# Test suite for agents/pr-creator.md: it pushes and opens the PR without
# rewriting history. A rebase and force push by a subagent is refused by
# the auto mode classifier, and a squash-merged PR does not need it; a
# branch that conflicts with main is reported back instead.

AGENT="agents/pr-creator.md"
ERRORS=0

check_criterion() {
    local name="$1"
    local check="$2"

    if eval "$check"; then
        echo "PASS: $name"
        return 0
    else
        echo "FAIL: $name"
        ERRORS=$((ERRORS + 1))
        return 1
    fi
}

# Extract YAML frontmatter between the first pair of --- delimiters
get_frontmatter() {
    local file="$1"
    awk '/^---$/{c++; if(c==2) exit} c==1 && !/^---$/{print}' "$file"
}

# Criterion 3: frontmatter tools covers all git subcommands (not just git push)
check_criterion 'agents/pr-creator.md declares tools: Write, Bash(git *), Bash(mktemp *), Bash(skali-work pr create *), edit, comment and question add' \
    "get_frontmatter '$AGENT' | grep -q '^tools: Write, Bash(git \*), Bash(mktemp \*), Bash(skali-work pr create \*), Bash(skali-work pr edit \*), Bash(skali-work pr comment \*), Bash(skali-work question add \*)$'"

check_criterion 'agents/pr-creator.md fetches origin main' \
    "grep -q 'git fetch origin main' '$AGENT'"

check_criterion 'agents/pr-creator.md checks for conflicts with git merge-tree' \
    "grep -q 'git merge-tree --write-tree' '$AGENT'"

check_criterion 'agents/pr-creator.md pushes with a plain git push -u' \
    "grep -q 'git push -u origin' '$AGENT'"

check_criterion 'agents/pr-creator.md never rebases' \
    "! grep -q 'git rebase' '$AGENT'"

check_criterion 'agents/pr-creator.md never force-pushes' \
    "! grep -qE -- '--force|push -f' '$AGENT'"

check_criterion 'agents/pr-creator.md stops and reports a conflict instead of resolving it' \
    "grep -qi 'do not push' '$AGENT' && grep -qi 'conflict' '$AGENT'"

# The Write tool refuses a file that exists and was not read, and mktemp makes
# one: the body was lost, and the pull request opened empty.
check_criterion 'agents/pr-creator.md makes a directory for the body, not the file itself' \
    "grep -qF 'mktemp -d -t pr-XXXXXX' '$AGENT' && grep -qF '<dir>/body.md' '$AGENT'"

check_criterion 'agents/pr-creator.md opens no pull request when the Write fails' \
    "tr '\n' ' ' < '$AGENT' | grep -qF 'If the Write fails, stop: return failure to the caller with its message, and open no pull request.'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All pr-creator push-recipe tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
