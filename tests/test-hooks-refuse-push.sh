#!/bin/bash

# Test suite for hooks/refuse-push-to-main.sh
# Validates PreToolUse hook that refuses git push to main/master

SCRIPT="hooks/refuse-push-to-main.sh"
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
check_criterion 'refuse-push-to-main.sh exists and is executable' \
    "[ -x '$SCRIPT' ]"

# Criterion 4: hooks.json has a PreToolUse Bash matcher invoking refuse-push-to-main.sh
check_criterion 'hooks.json has PreToolUse Bash matcher invoking refuse-push-to-main.sh' \
    "jq -e '[.hooks.PreToolUse[] | select(.matcher == \"Bash\") | .hooks[].command] | any(contains(\"refuse-push-to-main.sh\"))' '$HOOKS_JSON' > /dev/null"

check_criterion 'hooks.json PreToolUse refuse-push command uses \${CLAUDE_PLUGIN_ROOT}' \
    "jq -e '[.hooks.PreToolUse[] | select(.matcher == \"Bash\") | .hooks[].command | select(contains(\"refuse-push-to-main.sh\"))] | any(contains(\"CLAUDE_PLUGIN_ROOT\"))' '$HOOKS_JSON' > /dev/null"

# Criterion 5: existing PostToolUse entry is unchanged
check_criterion 'hooks.json PostToolUse Edit|Write|MultiEdit entry is unchanged' \
    "jq -e '.hooks.PostToolUse[] | select(.matcher == \"Edit|Write|MultiEdit\") | .hooks[0].command | contains(\"post-edit-lint.sh\")' '$HOOKS_JSON' > /dev/null"

HOOK_ABS="$(pwd)/$SCRIPT"

# Criterion 2: refusal cases — git push to main/master and variants are refused
refusal_cases=(
    'git push origin main'
    'git push origin master'
    'git push origin refs/heads/main'
    'git push origin HEAD:main'
    'git push -u origin main'
)

for cmd in "${refusal_cases[@]}"; do
    json="{\"tool_input\":{\"command\":\"$cmd\"}}"
    check_criterion "refused: $cmd (non-zero exit)" \
        "echo '$json' | bash '$HOOK_ABS' 2>/dev/null; [ \$? -ne 0 ]"
    check_criterion "refused: $cmd (stderr mentions pull request)" \
        "echo '$json' | bash '$HOOK_ABS' 2>&1 1>/dev/null | grep -qiE 'pull request|pr create'"
done

# Runs the hook on a command given as-is (jq builds the JSON, so quotes,
# newlines and && need no escaping) and prints its exit code
hook_exit() {
    jq -n --arg c "$1" '{tool_input:{command:$c}}' | bash "$HOOK_ABS" >/dev/null 2>&1
    echo $?
}

# A push to main chained after or inside other commands is still refused
chained_refusal_cases=(
    'git add . && git push origin main'
    'git commit -m x; git push -u origin HEAD:main'
    'cd repo && env GIT_TRACE=1 git push origin main'
    '( git push origin "main" )'
    $'git commit -m x\ngit push origin master'
)

for cmd in "${chained_refusal_cases[@]}"; do
    check_criterion "refused: chained push to main: ${cmd//$'\n'/\\n}" \
        "[ \"\$(hook_exit \"\$cmd\")\" -eq 2 ]"
done

# Words of other commands chained with a feature-branch push are not refs:
# gh pr create --base main is a pull request into main, not a push to it
chained_allow_cases=(
    'git push -u origin HEAD && gh pr create --base main --title x'
    'git commit -m "fix: x" && git push -u origin HEAD && gh pr create --base main'
    $'git commit -m x\ngit push -u origin HEAD\ngh pr create --base main --body "merge into main"'
    'git push origin feature/x; git log main..HEAD'
    'gh pr create --base main --title x'
)

for cmd in "${chained_allow_cases[@]}"; do
    check_criterion "allow: ${cmd//$'\n'/\\n}" \
        "[ \"\$(hook_exit \"\$cmd\")\" -eq 0 ]"
done

# Criterion 3: allow cases — exit 0 with no stdout

# git push to a feature branch
json_feature='{"tool_input":{"command":"git push origin feature/x"}}'
check_criterion 'allow: git push origin feature/x exits 0' \
    "echo '$json_feature' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"
check_criterion 'allow: git push origin feature/x has no stdout' \
    "[ -z \"\$(echo '$json_feature' | bash '$HOOK_ABS' 2>/dev/null)\" ]"

# HEAD:refs/heads/feat (non-main ref)
json_feat='{"tool_input":{"command":"git push origin HEAD:refs/heads/feat"}}'
check_criterion 'allow: git push origin HEAD:refs/heads/feat exits 0' \
    "echo '$json_feat' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"
check_criterion 'allow: git push origin HEAD:refs/heads/feat has no stdout' \
    "[ -z \"\$(echo '$json_feat' | bash '$HOOK_ABS' 2>/dev/null)\" ]"

# non-push command
json_status='{"tool_input":{"command":"git status"}}'
check_criterion 'allow: git status exits 0' \
    "echo '$json_status' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"
check_criterion 'allow: git status has no stdout' \
    "[ -z \"\$(echo '$json_status' | bash '$HOOK_ABS' 2>/dev/null)\" ]"

# empty tool_input.command
json_empty='{"tool_input":{"command":""}}'
check_criterion 'allow: empty command exits 0' \
    "echo '$json_empty' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"

# missing tool_input.command
json_missing='{"tool_input":{}}'
check_criterion 'allow: missing command field exits 0' \
    "echo '$json_missing' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All hooks-refuse-push tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
