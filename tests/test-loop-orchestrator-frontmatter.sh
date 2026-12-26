#!/bin/bash

# Test: agents/loop-orchestrator.md frontmatter is correctly constrained.
#
# AC 3: declares model: opus and tools list containing exactly
# Agent, Bash(gh issue list *), Bash(gh issue view *),
# Bash(gh pr merge --squash *), Bash(gh pr status), Bash(gh pr view *)
# and NO Read, NO Edit, NO Bash(just *), NO bare Bash(git *).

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

FILE="agents/loop-orchestrator.md"

check_criterion 'agents/loop-orchestrator.md exists' \
    "[ -f '$FILE' ]"

check_criterion 'agents/loop-orchestrator.md declares model: opus' \
    "get_frontmatter '$FILE' | grep -q '^model: opus$'"

check_criterion 'agents/loop-orchestrator.md tools does NOT contain Read' \
    "! get_frontmatter '$FILE' | grep '^tools:' | grep -q '\bRead\b'"

check_criterion 'agents/loop-orchestrator.md tools does NOT contain Edit' \
    "! get_frontmatter '$FILE' | grep '^tools:' | grep -q '\bEdit\b'"

check_criterion 'agents/loop-orchestrator.md tools does NOT contain Bash(just *)' \
    "! get_frontmatter '$FILE' | grep '^tools:' | grep -q 'Bash(just \*)'"

check_criterion 'agents/loop-orchestrator.md tools does NOT contain bare Bash(git *)' \
    "! get_frontmatter '$FILE' | grep '^tools:' | grep -q 'Bash(git \*)'"

check_criterion 'agents/loop-orchestrator.md tools contains Agent' \
    "get_frontmatter '$FILE' | grep '^tools:' | grep -q '\bAgent\b'"

check_criterion 'agents/loop-orchestrator.md tools contains Bash(gh issue list *)' \
    "get_frontmatter '$FILE' | grep '^tools:' | grep -q 'Bash(gh issue list \*)'"

check_criterion 'agents/loop-orchestrator.md tools contains Bash(gh issue view *)' \
    "get_frontmatter '$FILE' | grep '^tools:' | grep -q 'Bash(gh issue view \*)'"

check_criterion 'agents/loop-orchestrator.md cannot merge a pull request' \
    "! get_frontmatter '$FILE' | grep '^tools:' | grep -q 'gh pr merge'"

check_criterion 'agents/loop-orchestrator.md tools contains Bash(gh pr status)' \
    "get_frontmatter '$FILE' | grep '^tools:' | grep -q 'Bash(gh pr status)'"

check_criterion 'agents/loop-orchestrator.md tools contains Bash(gh pr view *)' \
    "get_frontmatter '$FILE' | grep '^tools:' | grep -q 'Bash(gh pr view \*)'"

text() { tr -s '\n ' ' ' < "$FILE"; }
check_criterion 'a blocker in another PRD holds a slice back' \
    "text | grep -qF 'Look up every other blocker, such as a slice of another PRD'"
check_criterion 'a slice by hand is not dispatched' \
    "text | grep -qF 'a slice that is **by hand**'"
check_criterion 'it returns at a pull request instead of polling' \
    "text | grep -qF 'Do not wait and do not poll'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All loop-orchestrator frontmatter tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
