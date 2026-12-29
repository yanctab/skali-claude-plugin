#!/bin/bash

# Test suite for hooks/pre-tool-use/rebase-before-pr.sh
# Validates PreToolUse hook that blocks gh pr create on a branch that
# conflicts with origin/main. Being behind main alone is fine: PRs are
# squash-merged.

SCRIPT="hooks/pre-tool-use/rebase-before-pr.sh"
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

# Criterion 4: script exists and is executable
check_criterion 'rebase-before-pr.sh exists and is executable' \
    "[ -x '$SCRIPT' ]"

# Criterion 9: hooks.json has PreToolUse Bash matcher invoking rebase-before-pr.sh
check_criterion 'hooks.json has PreToolUse Bash matcher invoking rebase-before-pr.sh' \
    "jq -e '[.hooks.PreToolUse[] | select(.matcher == \"Bash\") | .hooks[].command] | any(contains(\"rebase-before-pr.sh\"))' '$HOOKS_JSON' > /dev/null"

check_criterion 'hooks.json PreToolUse rebase-before-pr command uses \${CLAUDE_PLUGIN_ROOT}' \
    "jq -e '[.hooks.PreToolUse[] | select(.matcher == \"Bash\") | .hooks[].command | select(contains(\"rebase-before-pr.sh\"))] | any(contains(\"CLAUDE_PLUGIN_ROOT\"))' '$HOOKS_JSON' > /dev/null"

# Existing entries must not be disturbed
check_criterion 'hooks.json PostToolUse Edit|Write|MultiEdit entry is unchanged' \
    "jq -e '.hooks.PostToolUse[] | select(.matcher == \"Edit|Write|MultiEdit\") | .hooks[0].command | contains(\"post-edit-lint.sh\")' '$HOOKS_JSON' > /dev/null"

check_criterion 'hooks.json PreToolUse Bash matcher still has refuse-commit-on-main.sh' \
    "jq -e '[.hooks.PreToolUse[] | select(.matcher == \"Bash\") | .hooks[].command] | any(contains(\"refuse-commit-on-main.sh\"))' '$HOOKS_JSON' > /dev/null"

HOOK_ABS="$(pwd)/$SCRIPT"

# ── Behavioural tests — isolated temp git repos ──────────────────────────────

# Case (a): Bash command unrelated to gh pr create → hook exits 0
TMPDIR_A="$(mktemp -d)"
BARE_A="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_A" "$BARE_A"' EXIT

(
    cd "$BARE_A"
    git init --bare -q
    git symbolic-ref HEAD refs/heads/main
) 2>/dev/null

(
    cd "$TMPDIR_A"
    git init -q
    git checkout -q -b main 2>/dev/null || true
    git config user.email "test@test.com"
    git config user.name "Test"
    git remote add origin "$BARE_A"
    touch seed.txt
    git add seed.txt
    git commit -q -m "init"
    git push -q origin main 2>/dev/null
) 2>/dev/null

check_criterion 'case (a): non-gh-pr-create command exits 0' \
    "cd '$TMPDIR_A' && echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git status\"}}' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"

check_criterion 'case (a): gh issue view exits 0' \
    "cd '$TMPDIR_A' && echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh issue view 1\"}}' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"

# Case (b): gh pr create on an up-to-date branch → hook exits 0
TMPDIR_B="$(mktemp -d)"
BARE_B="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_A" "$BARE_A" "$TMPDIR_B" "$BARE_B"' EXIT

(
    cd "$BARE_B"
    git init --bare -q
    git symbolic-ref HEAD refs/heads/main
) 2>/dev/null

(
    cd "$TMPDIR_B"
    git init -q
    git checkout -q -b main 2>/dev/null || true
    git config user.email "test@test.com"
    git config user.name "Test"
    git remote add origin "$BARE_B"
    touch seed.txt
    git add seed.txt
    git commit -q -m "init"
    git push -q origin main 2>/dev/null
    git checkout -q -b feat/up-to-date 2>/dev/null
    touch feat.txt
    git add feat.txt
    git commit -q -m "feat"
) 2>/dev/null

check_criterion 'case (b): gh pr create on up-to-date branch exits 0' \
    "cd '$TMPDIR_B' && echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr create --title x --body y\"}}' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"

# Case (c): gh pr create on branch one commit behind origin/main → hook exits 2
#           stderr contains "rebase origin/main"
TMPDIR_C="$(mktemp -d)"
BARE_C="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_A" "$BARE_A" "$TMPDIR_B" "$BARE_B" "$TMPDIR_C" "$BARE_C"' EXIT

(
    cd "$BARE_C"
    git init --bare -q
    git symbolic-ref HEAD refs/heads/main
) 2>/dev/null

(
    cd "$TMPDIR_C"
    git init -q
    git checkout -q -b main 2>/dev/null || true
    git config user.email "test@test.com"
    git config user.name "Test"
    git remote add origin "$BARE_C"
    touch seed.txt
    git add seed.txt
    git commit -q -m "init"
    git push -q origin main 2>/dev/null
    # Branch off at this point
    git checkout -q -b feat/stale 2>/dev/null
    # Add a commit to main so the branch is behind
    git checkout -q main 2>/dev/null
    touch main-extra.txt
    git add main-extra.txt
    git commit -q -m "extra commit on main"
    git push -q origin main 2>/dev/null
    # Return to feature branch (now 1 commit behind origin/main)
    git checkout -q feat/stale 2>/dev/null
) 2>/dev/null

check_criterion 'case (c): gh pr create on a branch behind main without conflicts exits 0' \
    "cd '$TMPDIR_C' && echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr create --title x --body y\"}}' | bash '$HOOK_ABS'; [ \$? -eq 0 ]"

# Case (d): gh pr create on a branch whose change conflicts with origin/main → exit 2
TMPDIR_D="$(mktemp -d)"
BARE_D="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_A" "$BARE_A" "$TMPDIR_B" "$BARE_B" "$TMPDIR_C" "$BARE_C" "$TMPDIR_D" "$BARE_D"' EXIT

(
    cd "$BARE_D"
    git init --bare -q
    git symbolic-ref HEAD refs/heads/main
) 2>/dev/null

(
    cd "$TMPDIR_D"
    git init -q
    git checkout -q -b main 2>/dev/null || true
    git config user.email "test@test.com"
    git config user.name "Test"
    git remote add origin "$BARE_D"
    echo base > shared.txt
    git add shared.txt
    git commit -q -m "init"
    git push -q origin main 2>/dev/null
    git checkout -q -b feat/conflicting 2>/dev/null
    echo branch > shared.txt
    git commit -q -am "branch change"
    git checkout -q main 2>/dev/null
    echo main > shared.txt
    git commit -q -am "main change"
    git push -q origin main 2>/dev/null
    git checkout -q feat/conflicting 2>/dev/null
) 2>/dev/null

check_criterion 'case (d): gh pr create on a conflicting branch exits 2' \
    "cd '$TMPDIR_D' && echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr create --title x --body y\"}}' | bash '$HOOK_ABS' 2>/dev/null; [ \$? -eq 2 ]"

check_criterion 'case (d): stderr names the conflicting file' \
    "cd '$TMPDIR_D' && echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"gh pr create --title x --body y\"}}' | bash '$HOOK_ABS' 2>&1 1>/dev/null | grep -q 'shared.txt'"

check_criterion 'case (d): the hook leaves the branch and working tree untouched' \
    "cd '$TMPDIR_D' && [ \"\$(git branch --show-current)\" = feat/conflicting ] && [ -z \"\$(git status --porcelain)\" ] && [ \"\$(cat shared.txt)\" = branch ]"

# Case (e): only a pull request that the shell opens is gated
expect() { # <0 or 2> <command>
    local code=0
    jq -n --arg c "$2" '{tool_input: {command: $c}}' | (cd "$TMPDIR_D" && bash "$HOOK_ABS") > /dev/null 2>&1 || code=$?
    check_criterion "case (e), exit $1: ${2//$'\n'/\\n}" "[ $code -eq $1 ]"
}
for command in 'skali-work pr create --title x' 'git status && gh pr create --title x' \
    'url=$(skali-work pr create --title x)' 'bash -c "gh pr create"' 'GH_TOKEN=x gh pr create'; do
    expect 2 "$command"
done
for command in $'cat > t.sh <<E\ngh pr create --title x\nE' $'echo "text\ngh pr create"' \
    $'git commit -m "fix: x\n\nskali-work pr create"' 'echo "a && gh pr create"'; do
    expect 0 "$command"
done

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All rebase-before-pr hook tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
