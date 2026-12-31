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

check_criterion 'git merge main stderr names the fast-forward-only merge' \
    "echo '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git merge main\"}}' | bash '$HOOK_ABS' 2>&1 >/dev/null | grep -q -- 'git merge --ff-only origin/main'"

# Criterion 3: git merge --squash is still refused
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

# Only a merge that the shell runs is refused. jq builds the JSON, so the
# command is given as-is.
expect() { # <0 or 2> <command>
    local code=0
    jq -n --arg c "$2" '{tool_input: {command: $c}}' | bash "$HOOK_ABS" > /dev/null 2>&1 || code=$?
    check_criterion "exit $1: ${2//$'\n'/\\n}" "[ $code -eq $1 ]"
}

# a real merge, wherever it sits
for command in 'git fetch && git merge origin/main' 'git status; git merge x' 'true || git merge x' \
    'echo y | git merge x' 'git status & git merge x' $'git status\ngit merge x' 'x=$(git merge x)' \
    'echo "$(git merge x)"' 'echo `git merge x`' '(git merge x)' '{ git merge x; }' 'git merge;' \
    'env git merge x' 'env -u HOME git merge x' 'GIT_TRACE=1 git merge x' 'command git merge x' \
    'exec git merge x' 'eval git merge x' 'if git merge x; then echo; fi' 'if true; then git merge x; fi' \
    'for b in a; do git merge "$b"; done' '! git merge x' 'time git merge x' 'sudo -u me git merge x' \
    'timeout 60 git merge x' 'echo x | xargs git merge' 'find . -exec git merge x ;' '2>/dev/null git merge x' \
    'GIT_EDITOR="code --wait" git merge x' '/usr/bin/git merge x' '"git" merge x' 'case $x in a) git merge x;; esac' \
    $'git \\\n  merge x' 'eval "git merge x"' "eval 'cd a && git merge x'" 'bash -c "git merge x"' \
    "sh -c 'cd a; git merge x'" $'cat > n <<E\ntext\nE\ngit merge x' $'echo $\'it\\\'s\' && git merge x' \
    'f() { git merge x; }; f' 'function f { git merge x; }' $'echo $((1<<4))\ngit merge x'; do
    expect 2 "$command"
done
# text that a shell runs: from a heredoc, or its -c behind a program that runs another
for command in $'bash <<\'E\'\ncd a\ngit merge x\nE' $'sh -s <<E\ngit merge x\nE' $'/bin/bash <<-E\n\tgit merge x\n\tE' \
    $'cat <<A; bash <<B\ntext\nA\ngit merge x\nB' 'timeout 5 bash -c "cd x && git merge y"' \
    "nohup sh -c 'git merge x'" 'echo a | xargs -I{} bash -c "git merge {}"' 'nice -n 5 zsh -c "git merge x"' \
    'find . -name x -exec bash -c "git merge x" \;'; do
    expect 2 "$command"
done
for command in $'bash script.sh <<E\ngit merge x\nE' $'cat <<A; bash <<B\ngit merge x\nA\necho ok\nB'; do
    expect 0 "$command"
done
# Decided by the developer: text piped or given into a shell is refused, as the
# old hook did, and so are git's own options before merge
for command in 'echo "git merge x" | bash' "printf 'cd a; git merge x' | sh" 'echo "git merge x" | sudo bash -s' \
    'echo "git merge x" | /bin/zsh' 'echo x; echo "git merge y" | timeout 5 bash' 'bash <<< "git merge x"' \
    "sh <<< 'cd a && git merge x'" 'git -C ../app merge x' 'git -c core.editor=true merge x' \
    'git --git-dir=.git merge x' 'git -C "my app" merge x' 'cd a && git --no-pager -C b merge x'; do
    expect 2 "$command"
done
for command in 'echo "git merge x" | cat' 'echo "git merge x" | bash script.sh' 'git -C ../app merge-base a b' \
    'git -C ../app log --grep merge'; do
    expect 0 "$command"
done

# the words only, in text that the shell does not run
for command in $'cat > t.sh <<\'E\'\ngit merge main\nE' $'python3 - <<E\nx = 1; git merge x\nE' \
    'echo "git merge main"' "echo 'a && git merge main'" 'grep -rn "x\|git merge" tests' \
    'skali-work pr create --title "fix: x" --body "run git merge; git merge main"' \
    $'git commit -m "fix: x\n\ngit merge main"' 'git log --grep "git merge"' 'cat docs/git merge.md' \
    'ls # git merge main' 'MSG="do not git merge" env' 'bash -c "echo git merge"' \
    'bash tests/git-merge.sh'; do
    expect 0 "$command"
done

# A merge that only fast-forwards makes no merge commit
for command in 'git merge --ff-only origin/main' 'git merge -q --ff-only origin/main' \
    'git -C ../app merge --ff-only origin/main' \
    'git switch -q w && git merge -q --ff-only origin/main && git submodule update -q p'; do
    expect 0 "$command"
done
# any other merge is refused, also when another option undoes --ff-only
for command in 'git merge origin/main' 'git merge --no-ff x' 'git merge --squash x' 'git merge --ff x' \
    'git merge --ff-only --no-ff x' 'git merge --no-ff --ff-only x' 'git merge --ff-only --ff x' \
    'git merge --ff-only --squash x' 'git merge --ff-only --no-f x' 'git merge -- --ff-only'; do
    expect 2 "$command"
done
# each merge is judged on its own
for command in 'git merge --ff-only a && git merge b' 'git merge b; git merge --ff-only a' \
    'bash -c "git merge x" --ff-only' 'find . -exec git merge x \; -exec git merge --ff-only y \;'; do
    expect 2 "$command"
done
# --ff-only that is not an option of the merge does not let it through
for command in 'git merge x -m "take --ff-only"' 'git merge -m "--ff-only" x' "git merge --message '--ff-only' x" \
    'git merge -qm --ff-only x' 'git merge --mess --ff-only x' 'git merge -F --ff-only x' \
    'git merge x # --ff-only' $'git merge x <<E\n--ff-only\nE' 'git merge x $(echo --ff-only)' \
    'git merge x\ --ff-only' 'git merge x && echo --ff-only' 'git -C --ff-only merge x'; do
    expect 2 "$command"
done
# options with a value, before and after --ff-only
for command in 'git merge -m "a message" --ff-only x' 'git merge --ff-only -s ort x' \
    'git merge --message=m --ff-only x' 'git merge "--ff-only" x'; do
    expect 0 "$command"
done

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All hooks-refuse-merge tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
