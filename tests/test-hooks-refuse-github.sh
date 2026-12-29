#!/bin/bash

# Test: hooks/refuse-github.sh keeps a repo for Gitea away from GitHub.

HOOK="$(pwd)/hooks/refuse-github.sh"
ERRORS=0
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

for name in gitea github silent; do
    git init -q -b main "$WORK/$name"
    git -C "$WORK/$name" remote add origin "http://gitea.localhost:3000/club/app.git"
    git -C "$WORK/$name" remote add github git@github.com:club/app.git
    [[ $name == silent ]] || echo "{\"service\": \"$name\"}" > "$WORK/$name/.skali.json"
done
mkdir "$WORK/gitea/sub"

expect() { # <0 or 2> <folder> <command>
    local code=0
    jq -n --arg c "$3" --arg d "$WORK/$2" '{cwd: $d, tool_input: {command: $c}}' | bash "$HOOK" 2> /dev/null || code=$?
    if [[ $code -eq $1 ]]; then
        echo "PASS: $2, $code: $3"
    else
        echo "FAIL: $2, $code instead of $1: $3"
        ERRORS=$((ERRORS + 1))
    fi
}

for command in 'gh pr create --title x' 'cd sub && gh issue list' 'GH_TOKEN=x gh api user' 'n=$(gh pr list)' \
    'if gh pr view 1; then echo; fi' '/usr/bin/gh pr list' 'git status; gh issue view 3' \
    'git push github feat/x' 'git push -u github feat/x' 'git push git@github.com:club/app.git feat/x' \
    'git push https://github.com/club/app.git feat/x' 'git push https://me:pw@github.com/club/app feat/x' \
    'git push --repo github' 'git push --repo=github' 'git push --tags github'; do
    expect 2 gitea "$command"
done
for command in 'git push -u origin feat/x' 'git push' 'gt pr list' 'skali-work pr create --title gh' 'echo gh' \
    'git fetch github' 'cat .github/workflows/ci.yml' 'git log --grep "gh pr"' "cd $WORK/github && gh pr list"; do
    expect 0 gitea "$command"
done
# gh run as a command, wherever it sits
for command in 'env gh pr list' 'command gh pr list' 'x=$(echo a | gh pr list)' 'echo "$(gh pr view 1)"' \
    'echo `gh pr view 1`' $'git status\ngh pr list' 'true || /usr/local/bin/gh api user' \
    $'cat > b.md <<\'E\'\ntext\nE\ngh pr create --body-file b.md'; do
    expect 2 gitea "$command"
done
# the text of eval and of a shell's -c is run, also within each other
for command in 'eval "gh pr list"' "eval 'gh pr list'" 'eval gh pr list' 'bash -c "gh pr list"' "sh -c 'gh pr list'" \
    'zsh -c "git status && gh pr list"' '/bin/bash -lc "gh api user"' 'env X=1 bash -c "gh pr list"' \
    'bash -c "echo a; eval \"gh pr list\""' "bash -c 'sh -c \"gh pr list\"'" 'x=$(bash -c "gh pr list")' \
    $'bash <<\'E\'\ngh pr list\nE' 'timeout 5 bash -c "gh pr list"' 'echo "gh pr list" | bash' 'bash <<< "gh pr list"'; do
    expect 2 gitea "$command"
done
for command in 'bash -c "echo gh"' "eval 'echo \"gh pr list\"'" 'bash -n scripts/gh.sh'; do
    expect 0 gitea "$command"
done
# gh only named, in text that the shell does not run
for command in 'grep -n "pull request\|gh pr\|--title" skills/sync/SKILL.md' "rg 'gh (pr|issue)' skills" \
    'skali-work pr create --title "fix: x" --body "a stand-in for gh; gh pr checks | gh run"' \
    'git push -u origin feat/x && skali-work pr create --title "test: gh" --body "uses gh pr list && gh api"' \
    "echo 'a; gh pr list'" $'git commit -m "fix: x\n\ngh pr list"' \
    $'cat > b.md <<\'E\'\nThe selftest stands in for gh:\ngh pr create --title x\nE\nskali-work pr create --title "fix: x" --body-file b.md' \
    $'python3 - <<EOF\nimport os\ngh pr list\nEOF' $'cat <<-E\n\tgh pr list\n\tE'; do
    expect 0 gitea "$command"
done
expect 2 github "cd $WORK/gitea && gh pr list"
expect 2 github "git -C $WORK/gitea push github feat/x"
for folder in github silent; do
    expect 0 $folder 'gh pr list'
    expect 0 $folder 'git push github feat/x'
done
git -C "$WORK/gitea" remote set-url origin git@github.com:club/app.git
expect 2 gitea 'git push'
expect 2 gitea 'git push -u origin feat/x'

if jq -e '[.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[].command] | any(contains("refuse-github.sh"))' hooks/hooks.json > /dev/null; then
    echo "PASS: hooks.json runs it"
else
    echo "FAIL: hooks.json runs it"
    ERRORS=$((ERRORS + 1))
fi

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All refuse-github tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
