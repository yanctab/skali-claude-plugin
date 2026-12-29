#!/usr/bin/env bash
# refuse-push-to-main.sh
# Refuses git push when the target ref is main or master, also when the push
# names no branch (git push, git push origin HEAD) while main is checked out.
# Silent on allow. Writes a one-line refusal to stderr and exits 2 on deny.
#
# Hook event: PreToolUse
# Matcher: Bash

set -euo pipefail

# Read the PreToolUse JSON payload from stdin
payload="$(cat)"

# Extract tool_input.command; empty string if absent
command="$(printf '%s' "$payload" | jq -r '.tool_input.command // empty' 2>/dev/null || true)"

# If jq is absent or field is missing, allow silently
if [[ -z "$command" ]]; then
    exit 0
fi

# The directory the command starts in
start_dir="$(printf '%s' "$payload" | jq -r '.cwd // empty' 2>/dev/null || true)"

# shellcheck source=lib/git-push.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/git-push.sh"
# only what the shell runs: not a word in quoted text, a heredoc or a comment
command="$(command_code "$command")"
find_git_pushes "$command" "${start_dir:-$PWD}"

# Forbidden: main, master, refs/heads/main, refs/heads/master,
#            <src>:main, <src>:master, <src>:refs/heads/main, <src>:refs/heads/master,
#            and each of these with a leading + (force)
is_forbidden_ref() {
    local ref="${1#+}"
    # Strip any <src>: prefix (refspec like HEAD:main)
    local target="${ref##*:}"
    case "$target" in
        main|master|refs/heads/main|refs/heads/master)
            return 0
            ;;
    esac
    return 1
}

# pushes_to_main "<push arguments>" "<checked-out branch>"
pushes_to_main() {
    local branch="$2" token skip_next=false has_repo=false tags_only=false
    local redirect_re='^[0-9]*[<>]+(.*)$'
    local -a tokens positional=()
    read -ra tokens <<< "$1"

    for token in "${tokens[@]+"${tokens[@]}"}"; do
        # Drop quotes and closing brackets, so "main" and main) are seen
        token="${token//[\"\')\}]/}"
        if $skip_next; then
            skip_next=false
            continue
        fi
        if [[ "$token" =~ $redirect_re ]]; then
            # In "> file" the file is the next word
            if [[ -z "${BASH_REMATCH[1]}" ]]; then
                skip_next=true
            fi
            continue
        fi
        case "$token" in
            --repo) has_repo=true; skip_next=true ;;
            --repo=*) has_repo=true ;;
            -o|--push-option|--receive-pack|--exec) skip_next=true ;;
            --tags) tags_only=true ;;
            -*|'') ;;
            *) positional+=("$token") ;;
        esac
    done

    for token in "${positional[@]+"${positional[@]}"}"; do
        if is_forbidden_ref "$token"; then
            return 0
        fi
    done

    # The rest pushes to main only by pushing the checked-out branch
    if ! is_forbidden_ref "$branch"; then
        return 1
    fi

    for token in "${positional[@]+"${positional[@]}"}"; do
        case "${token#+}" in
            HEAD|@) return 0 ;;
        esac
    done

    # No refspec: at most the remote is named. --tags alone pushes only tags.
    if [[ ${#positional[@]} -eq 0 ]] || { [[ ${#positional[@]} -eq 1 ]] && ! $has_repo; }; then
        if ! $tags_only; then
            return 0
        fi
    fi
    return 1
}

for i in "${!GIT_PUSH_ARGS[@]}"; do
    if pushes_to_main "${GIT_PUSH_ARGS[$i]}" "${GIT_PUSH_BRANCHES[$i]}"; then
        echo "Refusing to push directly to main/master. Open a feature branch and use gh pr create to submit a pull request." >&2
        exit 2
    fi
done

exit 0
