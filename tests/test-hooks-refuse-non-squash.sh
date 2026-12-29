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

# Only a pull request merge that the shell runs is looked at, and --squash
# must be a word of that same command
expect() { # <0 or 2> <command>
    local code=0
    jq -n --arg c "$2" '{tool_input: {command: $c}}' | bash "$HOOK_ABS" > /dev/null 2>&1 || code=$?
    check_criterion "exit $1: ${2//$'\n'/\\n}" "[ $code -eq $1 ]"
}

for command in 'git fetch && gh pr merge 5' 'true; gh pr merge 5' 'echo y | gh pr merge 5' 'x=$(gh pr merge 5)' \
    'echo "$(gh pr merge 5)"' 'echo `gh pr merge 5`' 'env GH_TOKEN=x gh pr merge 5' 'GH_TOKEN="a b" gh pr merge 5' \
    '/usr/bin/gh pr merge 5' 'if gh pr merge 5; then echo; fi' 'eval "gh pr merge 5"' 'bash -c "gh pr merge 5"' \
    'gh pr merge 5 && echo --squash' 'gh pr merge 5 --squash && gh pr merge 6' 'gh pr merge 5 # --squash' \
    'gh pr merge 5 --body "use --squash"' "gh pr merge 5 -t 'a; --squash'" 'gh pr merge $(echo --squash)' \
    $'cat > n <<E\n--squash\nE\ngh pr merge 5'; do
    expect 2 "$command"
done

for command in 'gh pr merge 5 "--squash"' 'gh pr merge $(cat n) --squash' 'gh pr merge ${PR} --squash' \
    'gh pr merge `cat n` --squash' 'gh pr merge 5 2>&1 --squash' $'gh pr merge 5 \\\n  --squash' \
    'gh pr merge 5 --squash --body "$(cat <<E\ntext\nE\n)"' 'eval "gh pr merge 5 --squash"' \
    $'cat > t.sh <<\'E\'\ngh pr merge 5\nE' 'echo "gh pr merge 5"' "grep -n 'x; gh pr merge' README.md" \
    'skali-work pr create --title "fix: x" --body "gh pr merge needs it"' $'git commit -m "fix: x\n\ngh pr merge 5"' \
    'ls # gh pr merge 5' 'cat docs/gh pr merge.md'; do
    expect 0 "$command"
done

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All hooks-refuse-non-squash tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
