#!/usr/bin/env bash
# refuse-github.sh
# In a repo that says {"service": "gitea"} in .skali.json, refuses gh and a
# git push to GitHub: there, work gets to GitHub with `just sync` in
# skali-factory, see guard-sync.sh. Repos that say something else, or nothing, are left alone.
# Silent on allow. Writes the reason to stderr and exits 2 on deny.
#
# Hook event: PreToolUse
# Matcher: Bash

set -euo pipefail

payload="$(cat)"
command="$(printf '%s' "$payload" | jq -r '.tool_input.command // empty' 2> /dev/null || true)"
[[ "$command" == *gh* || "$command" == *push* ]] || exit 0
start_dir="$(printf '%s' "$payload" | jq -r '.cwd // empty' 2> /dev/null || true)"

# shellcheck source=lib/git-push.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/git-push.sh"
# shellcheck source=lib/repo-service.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/repo-service.sh"
# shellcheck source=lib/command-code.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/command-code.sh"

# only what the shell runs: not a word in quoted text, a heredoc or a comment
command="$(command_code "$command")"

find_program_dirs gh "$command" "${start_dir:-$PWD}"
for dir in "${PROGRAM_DIRS[@]+"${PROGRAM_DIRS[@]}"}"; do
    if [[ "$(repo_service "$dir")" == gitea ]]; then
        echo "Refused: this repo is on Gitea (.skali.json), so gh is not used here. Use skali-work for features, stories and pull requests, or gt for the rest." >&2
        exit 2
    fi
done

# Prints the address that a push with the words $2 goes to from folder $1.
push_address() {
    local dir="$1" token target="" skip=false
    local -a tokens
    read -ra tokens <<< "$2"
    for token in "${tokens[@]+"${tokens[@]}"}"; do
        token="${token//[\"\')\}]/}"
        if $skip; then
            skip=false
            continue
        fi
        case "$token" in
            --repo=*) target="${token#--repo=}"; break ;;
            --repo) ;; # its value is the next word that is no option
            -o | --push-option | --receive-pack | --exec) skip=true ;;
            -* | '') ;;
            *) target="$token"; break ;;
        esac
    done
    if [[ -z "$target" ]]; then
        target="$(git -C "$dir" rev-parse --abbrev-ref '@{push}' 2> /dev/null)" || target=""
        target="${target%%/*}"
        target="${target:-origin}"
    fi
    git -C "$dir" remote get-url --push "$target" 2> /dev/null || printf '%s\n' "$target"
}

find_git_pushes "$command" "${start_dir:-$PWD}"
for i in "${!GIT_PUSH_ARGS[@]}"; do
    dir="${GIT_PUSH_DIRS[$i]}"
    [[ "$(repo_service "$dir")" == gitea ]] || continue
    if is_github_address "$(push_address "$dir" "${GIT_PUSH_ARGS[$i]}")"; then
        echo "Refused: this repo is on Gitea (.skali.json), and this push goes to GitHub. Push to origin. The orchestrating session brings main to GitHub, with skali:sync." >&2
        exit 2
    fi
done
exit 0
