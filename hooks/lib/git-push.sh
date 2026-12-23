#!/usr/bin/env bash
# git-push.sh
# Finds the git push invocations in a Bash tool command, for hooks that
# gate on a push. Source it; it defines functions and runs nothing.
#
#   find_git_pushes "<command>" ["<start dir>"]
#
# Sets two arrays with one entry per git push in the command:
#
#   GIT_PUSH_ARGS      the words after "push", up to the end of that simple
#                      command. A push with no arguments gives an empty entry,
#                      so ${#GIT_PUSH_ARGS[@]} counts pushes.
#   GIT_PUSH_BRANCHES  the branch that is checked out when the push runs, after
#                      any earlier git switch or git checkout in the command.
#                      Empty for a detached HEAD or outside a repo. The repo is
#                      found from the start dir (default: the current one),
#                      moved by an earlier cd and by git -C.
#
# The command is split at &&, ||, ;, |, & and line breaks, so a push is
# found wherever it sits in a chain, and the words of the commands chained
# with it (such as gh pr create --base main) are not taken as its arguments.
# The split does not know about quotes: a separator inside a quoted string
# splits there too.

# Prints the directory reached from $1 by going to $2. Prints $1 when that
# directory can't be found, e.g. because $2 holds a variable.
_git_push_enter_dir() {
    local from="$1" to="$2"
    to="${to//[\"\']/}"
    # shellcheck disable=SC2088  # a literal ~ in the command text
    if [[ "$to" == '~' || "$to" == '~/'* ]]; then
        to="$HOME${to:1}"
    fi
    (cd "$from" 2>/dev/null && CDPATH='' cd -- "$to" 2>/dev/null && pwd) || printf '%s\n' "$from"
}

# Prints the branch that git switch/checkout with the words $2 changes to in
# directory $1. Prints nothing when it changes no branch (it restores files).
_git_push_switched_branch() {
    local dir="$1" word create=false
    local -a words
    read -ra words <<< "$2"
    for word in "${words[@]+"${words[@]}"}"; do
        word="${word//[\"\')\}]/}"
        if $create; then
            printf '%s\n' "$word"
            return 0
        fi
        case "$word" in
            --) return 0 ;;
            -b|-B|-c|-C|--create|--force-create|--orphan) create=true ;;
            -*|'') ;;
            *)
                # Without a create option, the name must be a known branch
                if [[ -n "$(git -C "$dir" for-each-ref "refs/heads/$word" "refs/remotes/*/$word" 2>/dev/null)" ]]; then
                    printf '%s\n' "$word"
                fi
                return 0
                ;;
        esac
    done
}

find_git_pushes() {
    local segments="$1" dir="${2:-$PWD}" switched="" op segment git_dir args branch

    # Join lines continued with a backslash, then split
    segments="${segments//\\$'\n'/ }"
    for op in '&&' '||' ';' '|' '&'; do
        segments="${segments//"$op"/$'\n'}"
    done

    # A git command, optionally behind env, VAR=value assignments and with
    # git's own -C <dir> and -c <name>=<value> options
    local git_re='^(env[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*git(([[:space:]]+-[cC][[:space:]]+[^[:space:]]+)*)[[:space:]]+(push|switch|checkout)([[:space:]]|$)'
    local dir_re='[[:space:]]-C[[:space:]]+([^[:space:]]+)'
    local cd_re='^cd[[:space:]]+(.*[^[:space:])}])'

    GIT_PUSH_ARGS=()
    GIT_PUSH_BRANCHES=()
    while IFS= read -r segment; do
        # Drop leading whitespace, subshell/group openers and shell keywords
        segment="$(printf '%s' "$segment" | sed -E 's/^([[:space:]]|[({!]|(then|do|else|exec|command)[[:space:]])*//')"

        if [[ "$segment" =~ $cd_re ]]; then
            dir="$(_git_push_enter_dir "$dir" "${BASH_REMATCH[1]}")"
            continue
        fi
        if [[ ! "$segment" =~ $git_re ]]; then
            continue
        fi

        args="${segment:${#BASH_REMATCH[0]}}"
        op="${BASH_REMATCH[5]}"
        git_dir="$dir"
        if [[ "${BASH_REMATCH[3]}" =~ $dir_re ]]; then
            git_dir="$(_git_push_enter_dir "$dir" "${BASH_REMATCH[1]}")"
        fi

        if [[ "$op" == push ]]; then
            branch="${switched:-$(git -C "$git_dir" symbolic-ref --quiet --short HEAD 2>/dev/null || true)}"
            GIT_PUSH_ARGS+=("$args")
            GIT_PUSH_BRANCHES+=("$branch")
        else
            branch="$(_git_push_switched_branch "$git_dir" "$args")"
            switched="${branch:-$switched}"
        fi
    done <<< "$segments"
}
