#!/usr/bin/env bash
# refuse-git-merge.sh
# Refuses every git merge but one that only fast-forwards (--ff-only), which
# moves the branch and fails instead of making a merge commit.
# Silent on allow. Writes the reason to stderr, which is what Claude is
# shown, and exits 2 on deny.
#
# Hook event: PreToolUse
# Matcher: Bash
#
# Squash merges must be performed via: gh pr merge --squash

set -euo pipefail

# Read the PreToolUse JSON payload from stdin
payload="$(cat)"

# Extract tool_input.command; empty string if absent
command="$(printf '%s' "$payload" | jq -r '.tool_input.command // empty')"

[[ "$command" == *merge* ]] || exit 0

# shellcheck source=lib/command-code.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/command-code.sh"

# `git merge` run by the shell, as a whole word: not git merge-base and the
# like, and not the words in quoted text, a heredoc or a comment. git's own
# options may come before it, with their values: git -C <folder> merge
git_merge='git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+merge'
# Says whether a git merge can only fast-forward: --ff-only is among the words
# after merge, and no option there undoes it
only_fast_forwards() { # <simple command that runs git merge>
    local words word after_merge="" value="" ff_only=""
    # an escaped blank does not end a word
    read -r -a words <<< "${1//\\[[:blank:]]/_}"
    for word in "${words[@]}"; do
        if [[ -z "$after_merge" ]]; then
            if [[ "$word" == merge ]]; then after_merge=1; fi
            continue
        fi
        # the value of an option, such as the message after -m
        if [[ -n "$value" ]]; then value=""; continue; fi
        case "$word" in
            --) break ;;
            --ff-only) ff_only=1 ;;
            # git also takes the start of an option's name
            --ff | --no-f* | --sq*) return 1 ;;
            # another git in the same words: find . -exec … \; -exec git merge …
            git | /*/git) return 1 ;;
            --*=*) ;;
            --m* | --fil* | --str* | --in* | --cle*) value=1 ;;
            --*) ;;
            -*) [[ ! "$word" =~ ^-[enqv]*[mFsX]$ ]] || value=1 ;;
        esac
    done
    [[ -n "$ff_only" ]]
}

# each git merge is judged on its own
refused=""
while IFS= read -r run; do
    [[ -z "$run" ]] || only_fast_forwards "$run" || refused=1
done <<< "$(runs_of "$command" "$git_merge")"
[[ -n "$refused" ]] || exit 0

echo "Refused: git merge is disabled in this plugin. Pull requests are squash-merged (gh pr merge --squash)." >&2
echo "A branch with no commits of its own: move it up to main with git merge --ff-only origin/main." >&2
echo "A branch of your own that conflicts with main: rebase it on origin/main." >&2
exit 2
