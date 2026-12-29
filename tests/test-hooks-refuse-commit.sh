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

# The branch is the one of the folder that the commit runs in
REPO="$TMPDIR_NOGIT/repo"
TREE="$TMPDIR_NOGIT/tree"
git init -q -b main "$REPO"
git -C "$REPO" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init
git -C "$REPO" worktree add -q -b feat/x "$TREE"

# hook <start dir> <command>: the hook's exit code
hook() {
    jq -n --arg cwd "$1" --arg c "$2" '{cwd: $cwd, tool_input: {command: $c}}' |
        (cd "$1" && bash "$HOOK_ABS") 2> /dev/null
    echo $?
}
allowed() { check_criterion "allowed: $1" "[ \"\$(hook '$2' '$3')\" = 0 ]"; }
refused() { check_criterion "refused: $1" "[ \"\$(hook '$2' '$3')\" = 2 ]"; }

allowed "git -C a worktree on a feature branch, from main" "$REPO" "git -C $TREE commit -m x"
allowed "cd to that worktree first" "$REPO" "cd $TREE && git add -A && git commit -m x"
allowed "a new branch in the same command" "$REPO" "git switch -c feat/y && git commit -m x"
allowed "a folder that the command makes itself" "$REPO" "git worktree add -b feat/z $TREE-2 && cd $TREE-2 && git commit -m x"
allowed "a folder in a variable" "$REPO" "git -C \$W commit -m x"
allowed "another git command with the word commit" "$REPO" "git log --grep commit"
refused "git -C main, from a feature branch" "$TREE" "git -C $REPO commit -m x"
refused "cd to main first" "$TREE" "cd $REPO && git commit -m x"
refused "a commit after another command" "$REPO" "git add -A && git commit -m x"
refused "a commit with git options" "$REPO" "git -c user.name=t commit -m x"
refused "a commit inside \$( )" "$REPO" 'x=$(git commit -m x)'
refused "a commit inside backquotes" "$REPO" 'echo `git commit -m x`'
refused "a commit given to eval" "$REPO" 'eval "git commit -m x"'
refused "a commit given to bash -c" "$REPO" 'bash -c "git add -A && git commit -m x"'
refused "a commit behind if" "$REPO" 'if git commit -m x; then echo; fi'
refused "a commit piped into a shell" "$REPO" 'echo "git commit -m x" | bash'
refused "a commit given to a shell as a here-string" "$REPO" 'bash <<< "git commit -m x"'
allowed "a heredoc that names a commit" "$REPO" $'cat > t.sh <<E\ngit commit -m x\nE'
allowed "a quoted string that names a commit" "$REPO" 'echo "a && git commit -m x"'
allowed "a body that names a commit" "$REPO" 'skali-work pr create --title x --body "no; git commit on main"'

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All hooks-refuse-commit tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
