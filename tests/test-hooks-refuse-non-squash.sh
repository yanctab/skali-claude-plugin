#!/bin/bash

# Test suite for hooks/refuse-non-squash-pr-merge.sh
# Validates PreToolUse hook that refuses gh pr merge without --squash

SCRIPT="hooks/refuse-non-squash-pr-merge.sh"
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
check_criterion 'refuse-non-squash-pr-merge.sh exists and is executable' \
    "[ -x '$SCRIPT' ]"

# Criterion 5: hooks.json has PreToolUse Bash matcher referencing refuse-non-squash-pr-merge.sh
check_criterion 'hooks.json has PreToolUse Bash matcher invoking refuse-non-squash-pr-merge.sh' \
    "jq -e '[.hooks.PreToolUse[] | select(.matcher == \"Bash\") | .hooks[].command] | any(contains(\"refuse-non-squash-pr-merge.sh\"))' '$HOOKS_JSON' > /dev/null"

# Criterion 6: existing PostToolUse entry for Edit|Write|MultiEdit is unchanged
check_criterion 'hooks.json PostToolUse Edit|Write|MultiEdit entry is unchanged' \
    "jq -e '.hooks.PostToolUse[] | select(.matcher == \"Edit|Write|MultiEdit\") | .hooks[0].command | contains(\"post-edit-lint.sh\")' '$HOOKS_JSON' > /dev/null"

HOOK_ABS="$(pwd)/$SCRIPT"

# Criterion 4: unrelated command exits 0 silently
check_criterion 'unrelated command ls exits 0 silently' \
    "output=\$(echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"ls\"}}' | bash '$HOOK_ABS'); [ \$? -eq 0 ] && [ -z \"\$output\" ]"

# Criterion 2a: gh pr merge 42 --squash is allowed (exit 0 silently)
check_criterion 'gh pr merge 42 --squash exits 0 silently' \
    "output=\$(echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr merge 42 --squash\"}}' | bash '$HOOK_ABS'); [ \$? -eq 0 ] && [ -z \"\$output\" ]"

# Criterion 2b: gh pr merge --squash --delete-branch 42 is allowed (exit 0 silently)
check_criterion 'gh pr merge --squash --delete-branch 42 exits 0 silently' \
    "output=\$(echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr merge --squash --delete-branch 42\"}}' | bash '$HOOK_ABS'); [ \$? -eq 0 ] && [ -z \"\$output\" ]"

# Criterion 3a: bare gh pr merge 42 is refused with non-zero exit
check_criterion 'bare gh pr merge 42 exits non-zero' \
    "echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr merge 42\"}}' | bash '$HOOK_ABS' > /dev/null 2>&1; [ \$? -ne 0 ]"

# Criterion 3a: bare gh pr merge 42 stderr mentions --squash
check_criterion 'bare gh pr merge 42 stderr mentions --squash' \
    "echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr merge 42\"}}' | bash '$HOOK_ABS' 2>&1 >/dev/null | grep -q -- '--squash'"

# Criterion 3b: gh pr merge 42 --merge is refused with non-zero exit
check_criterion 'gh pr merge 42 --merge exits non-zero' \
    "echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr merge 42 --merge\"}}' | bash '$HOOK_ABS' > /dev/null 2>&1; [ \$? -ne 0 ]"

check_criterion 'gh pr merge 42 --merge stderr mentions --squash' \
    "echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr merge 42 --merge\"}}' | bash '$HOOK_ABS' 2>&1 >/dev/null | grep -q -- '--squash'"

# Criterion 3c: gh pr merge 42 --rebase is refused with non-zero exit
check_criterion 'gh pr merge 42 --rebase exits non-zero' \
    "echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr merge 42 --rebase\"}}' | bash '$HOOK_ABS' > /dev/null 2>&1; [ \$? -ne 0 ]"

check_criterion 'gh pr merge 42 --rebase stderr mentions --squash' \
    "echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr merge 42 --rebase\"}}' | bash '$HOOK_ABS' 2>&1 >/dev/null | grep -q -- '--squash'"

# A long command: the hook still reads the match when much follows it
long_command() { # <first line>
    { echo "$1"; head -c 200000 /dev/zero | tr '\0' x; } |
        jq -Rs '{tool_name: "Bash", tool_input: {command: .}}'
}
check_criterion 'a long command with a pull request merge and no --squash exits 2' \
    "long_command 'gh pr merge 42' | bash '$HOOK_ABS' 2>/dev/null; [ \$? -eq 2 ]"
check_criterion 'a long command with a squash merge of a pull request exits 0' \
    "long_command 'gh pr merge 42 --squash' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All hooks-refuse-non-squash tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
