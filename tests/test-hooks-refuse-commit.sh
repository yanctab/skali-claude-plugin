#!/bin/bash

# Test suite for hooks/refuse-commit-on-main.sh
# Validates PreToolUse hook that refuses git commit on main/master branches

SCRIPT="hooks/refuse-commit-on-main.sh"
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
check_criterion 'refuse-commit-on-main.sh exists and is executable' \
    "[ -x '$SCRIPT' ]"

# Criterion 5: hooks.json has PreToolUse Bash matcher referencing refuse-commit-on-main.sh
check_criterion 'hooks.json has PreToolUse Bash matcher invoking refuse-commit-on-main.sh' \
    "jq -e '.hooks.PreToolUse[] | select(.matcher == \"Bash\") | .hooks[0].command | contains(\"refuse-commit-on-main.sh\")' '$HOOKS_JSON' > /dev/null"

# Criterion 5b: hooks.json PreToolUse Bash matcher uses ${CLAUDE_PLUGIN_ROOT}
check_criterion 'hooks.json PreToolUse Bash matcher command uses ${CLAUDE_PLUGIN_ROOT}' \
    "grep -q 'CLAUDE_PLUGIN_ROOT' '$HOOKS_JSON' && jq -e '.hooks.PreToolUse[] | select(.matcher == \"Bash\") | .hooks[0].command | contains(\"CLAUDE_PLUGIN_ROOT\")' '$HOOKS_JSON' > /dev/null"

# Criterion 6: existing PostToolUse entry for Edit|Write|MultiEdit is unchanged
check_criterion 'hooks.json PostToolUse Edit|Write|MultiEdit entry is unchanged' \
    "jq -e '.hooks.PostToolUse[] | select(.matcher == \"Edit|Write|MultiEdit\") | .hooks[0].command | contains(\"post-edit-lint.sh\")' '$HOOKS_JSON' > /dev/null"

# Behavioural tests — use a temporary git repo
TMPDIR_TEST="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_TEST"' EXIT

# Set up a minimal git repo with main branch
(
    cd "$TMPDIR_TEST"
    git init -q
    git checkout -q -b main
    git config user.email "test@test.com"
    git config user.name "Test"
    touch README.md
    git add README.md
    git commit -q -m "init"
) 2>/dev/null

HOOK_ABS="$(pwd)/$SCRIPT"

# Criterion 2: git commit on main exits 2 and shows branch name + git checkout -b
RESULT_STDERR=$(cd "$TMPDIR_TEST" && echo '{"tool_name":"Bash","tool_input":{"command":"git commit -m x"}}' | bash "$HOOK_ABS" 2>&1 1>/dev/null; echo "exit:$?")
check_criterion 'git commit on main exits 2' \
    "cd '$TMPDIR_TEST' && echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m x\"}}' | bash '$HOOK_ABS' 2>/dev/null; [ \$? -eq 2 ]"

check_criterion 'git commit on main stderr mentions branch name' \
    "cd '$TMPDIR_TEST' && echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m x\"}}' | bash '$HOOK_ABS' 2>&1 1>/dev/null | grep -q 'main'"

check_criterion 'git commit on main stderr mentions git checkout -b' \
    "cd '$TMPDIR_TEST' && echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m x\"}}' | bash '$HOOK_ABS' 2>&1 1>/dev/null | grep -q 'git checkout -b'"

# Criterion 3: non-git-commit Bash command exits 0 on main
check_criterion 'non-git-commit command (git status) exits 0 on main' \
    "cd '$TMPDIR_TEST' && echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git status\"}}' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"

# Criterion 4: git commit on feature branch exits 0
(
    cd "$TMPDIR_TEST"
    git checkout -q -b feature/my-feature 2>/dev/null
) 2>/dev/null

check_criterion 'git commit on feature branch exits 0' \
    "cd '$TMPDIR_TEST' && echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m x\"}}' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"

# Criterion 2b: also refuse on master
(
    cd "$TMPDIR_TEST"
    git checkout -q -b master 2>/dev/null
) 2>/dev/null

check_criterion 'git commit on master exits 2' \
    "cd '$TMPDIR_TEST' && echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m x\"}}' | bash '$HOOK_ABS' 2>/dev/null; [ \$? -eq 2 ]"

# Criterion (outside git work tree): exits 0 silently
TMPDIR_NOGIT="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_TEST" "$TMPDIR_NOGIT"' EXIT

check_criterion 'outside git work tree exits 0' \
    "cd '$TMPDIR_NOGIT' && echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m x\"}}' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All hooks-refuse-commit tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
