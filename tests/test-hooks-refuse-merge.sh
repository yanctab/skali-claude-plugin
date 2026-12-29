#!/bin/bash

# Test suite for hooks/refuse-git-merge.sh
# Validates PreToolUse hook that refuses git merge invocations

SCRIPT="hooks/refuse-git-merge.sh"
HOOKS_JSON="hooks/hooks.json"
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

# Criterion 1: script exists and is executable
check_criterion 'refuse-git-merge.sh exists and is executable' \
    "[ -x '$SCRIPT' ]"

# Criterion 6: hooks.json has PreToolUse Bash matcher referencing refuse-git-merge.sh
check_criterion 'hooks.json has PreToolUse Bash matcher invoking refuse-git-merge.sh' \
    "jq -e '[.hooks.PreToolUse[] | select(.matcher == \"Bash\") | .hooks[].command] | any(contains(\"refuse-git-merge.sh\"))' '$HOOKS_JSON' > /dev/null"

# Criterion 7: existing PostToolUse entry for Edit|Write|MultiEdit is unchanged
check_criterion 'hooks.json PostToolUse Edit|Write|MultiEdit entry is unchanged' \
    "jq -e '.hooks.PostToolUse[] | select(.matcher == \"Edit|Write|MultiEdit\") | .hooks[0].command | contains(\"post-edit-lint.sh\")' '$HOOKS_JSON' > /dev/null"

HOOK_ABS="$(pwd)/$SCRIPT"

# Criterion 2: git merge main is refused with exit 2 and stderr mentions squash
check_criterion 'git merge main exits 2' \
    "echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git merge main\"}}' | bash '$HOOK_ABS' 2>/dev/null; [ \$? -eq 2 ]"

check_criterion 'git merge main stderr mentions squash' \
    "echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git merge main\"}}' | bash '$HOOK_ABS' 2>&1 >/dev/null | grep -q 'squash'"

# Criterion 3: git merge --squash is still refused (no allowlist)
check_criterion 'git merge --squash feature exits 2' \
    "echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git merge --squash feature\"}}' | bash '$HOOK_ABS' 2>/dev/null; [ \$? -eq 2 ]"

# Criterion 4: near-miss git merge-base is not blocked
check_criterion 'git merge-base exits 0 (not falsely blocked)' \
    "echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git merge-base HEAD main\"}}' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"

check_criterion 'git merge-tree exits 0 (not falsely blocked)' \
    "echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git merge-tree HEAD main feature\"}}' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"

# Criterion 5: benign command exits 0 silently
check_criterion 'git status exits 0 silently' \
    "output=\$(echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git status\"}}' | bash '$HOOK_ABS'); [ \$? -eq 0 ] && [ -z \"\$output\" ]"

# A long command: the hook still refuses when much follows the match
long_command() { # <first line>
    { echo "$1"; head -c 200000 /dev/zero | tr '\0' x; } |
        jq -Rs '{tool_name: "Bash", tool_input: {command: .}}'
}
check_criterion 'a long command that merges exits 2' \
    "long_command 'git merge main' | bash '$HOOK_ABS' 2>/dev/null; [ \$? -eq 2 ]"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All hooks-refuse-merge tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
