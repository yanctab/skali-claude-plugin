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

# Values of options are not refs, and a + (force) refspec to main still is one
check_criterion 'allow: -o value named main' \
    "[ \"\$(hook_exit 'git push -o main origin feat/x')\" -eq 0 ]"
check_criterion 'allow: --push-option value named main' \
    "[ \"\$(hook_exit 'git push --push-option main origin feat/x')\" -eq 0 ]"
check_criterion 'allow: --repo value named main' \
    "[ \"\$(hook_exit 'git push --repo main feat/x')\" -eq 0 ]"
check_criterion 'refused: push to main after an option value' \
    "[ \"\$(hook_exit 'git push -o ci.skip origin main')\" -eq 2 ]"
check_criterion 'refused: +main' \
    "[ \"\$(hook_exit 'git push origin +main')\" -eq 2 ]"
check_criterion 'refused: push to main behind git -c' \
    "[ \"\$(hook_exit 'git -c push.default=current push origin main')\" -eq 2 ]"
check_criterion 'refused: push to main over a continued line' \
    "[ \"\$(hook_exit \$'git push \\\\\\n  origin main')\" -eq 2 ]"

# A push that names no branch pushes the current one, so the answer depends on
# the repo. Two throwaway repos: one on main, one on a feature branch.
TMP_REPOS="$(mktemp -d)"
trap 'rm -rf "$TMP_REPOS"' EXIT
for b in main feat; do
    git init -q -b "$b" "$TMP_REPOS/on-$b"
    git -C "$TMP_REPOS/on-$b" -c user.name=t -c user.email=t@example.com \
        -c commit.gpgsign=false commit -q --allow-empty -m init
done
git -C "$TMP_REPOS/on-main" branch feat/old
git -C "$TMP_REPOS/on-feat" branch main

# check_in <repo> <expected exit code> <command>
check_in() {
    local got
    got="$(jq -n --arg c "$3" --arg d "$TMP_REPOS/$1" '{cwd:$d,tool_input:{command:$c}}' \
        | bash "$HOOK_ABS" >/dev/null 2>&1; echo $?)"
    check_criterion "$1, exit $2: $3" "[ '$got' -eq '$2' ]"
}

check_in on-main 2 'git push'
check_in on-main 2 'git push origin'
check_in on-main 2 'git push -u origin HEAD'
check_in on-main 2 'git push origin @'
check_in on-main 2 'git push origin 2>&1 | tail -5'
check_in on-main 2 'git push origin > /dev/null'
check_in on-main 2 'git commit -m x && git push'
check_in on-main 2 'git checkout README.md && git push'
check_in on-main 2 'git checkout -- feat/old && git push'
check_in on-main 0 'git push origin feat/x'
check_in on-main 0 'git push origin HEAD:feat/x'
check_in on-main 0 'git push origin --tags'
check_in on-main 0 'git checkout -b feat/x && git push -u origin HEAD'
check_in on-main 0 'git switch -c feat/x origin/main && git push'
check_in on-main 0 'git switch feat/old && git push'
check_in on-main 0 'cd ../on-feat && git push'
check_in on-main 0 'git -C ../on-feat push'
check_in on-feat 0 'git push'
check_in on-feat 0 'git push -u origin HEAD'
check_in on-feat 2 'git switch main && git push'
check_in on-feat 2 'cd ../on-main && git push'
check_in on-feat 2 'git -C ../on-main push'

# A push that the shell runs inside $( ), eval or a shell's -c
for command in 'x=$(git push origin main)' 'echo "$(git push origin main)"' 'echo `git push origin main`' \
    'eval "git push origin main"' 'bash -c "git push origin main"' "sh -c 'cd a && git push origin main'" \
    'eval git push origin main' 'if git push origin main; then echo; fi' 'git push origin $(cat n):main' \
    'git push origin main &>log' $'echo $\'it\\\'s\' && git push origin main' \
    'echo "git push origin main" | bash' 'bash <<< "git push origin main"' $'bash <<E\ngit push origin main\nE'; do
    check_criterion "refused: ${command//$'\n'/\\n}" "[ \"\$(hook_exit \"\$command\")\" -eq 2 ]"
done
check_in on-main 2 'x=$(git push)'
check_in on-main 2 'git push &>log'
check_in on-feat 0 'git push origin $(git branch --show-current)'

# The words only, in text that the shell does not run
for command in $'cat > t.sh <<\'E\'\ngit push origin main\nE' 'echo "a && git push origin main"' \
    'skali-work pr create --title "fix: x" --body "never; git push origin main"' \
    $'git commit -m "fix: x\n\ngit push origin main"' 'grep -n "x\|git push origin main" README.md' \
    'ls # ; git push origin main'; do
    check_criterion "allow: ${command//$'\n'/\\n}" "[ \"\$(hook_exit \"\$command\")\" -eq 0 ]"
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
