#!/usr/bin/env bash
# git-push.sh
# Finds the git push or git commit invocations in a Bash tool command, for
# hooks that gate on them. Source it; it defines functions and runs nothing.
#
#   find_git_pushes "<command>" ["<start dir>"]
#   find_git_commits "<command>" ["<start dir>"]
#
# find_git_commits sets GIT_COMMIT_BRANCHES in the same way as below, with one
# difference: when a folder cannot be found, because it is in a variable or an
# earlier part of the command makes it, the branch is unknown and left empty.
# A commit can be undone, so a hook need not guess; a push stays strict.
#
#   find_program_dirs <program> "<command>" ["<start dir>"]
#
# find_program_dirs sets PROGRAM_DIRS: the folder that each run of another
# program starts in, one entry per run.
#
# find_git_pushes sets three arrays with one entry per git push in the command:
#
#   GIT_PUSH_ARGS      the words after "push", up to the end of that simple
#                      command. A push with no arguments gives an empty entry,
#                      so ${#GIT_PUSH_ARGS[@]} counts pushes.
#   GIT_PUSH_BRANCHES  the branch that is checked out when the push runs, after
#                      any earlier git switch or git checkout in the command.
#                      Empty for a detached HEAD or outside a repo. The repo is
#                      found from the start dir (default: the current one),
#                      moved by an earlier cd and by git -C.
#   GIT_PUSH_DIRS      the folder that the push runs in.
#
# The command is split into its simple commands (simple_commands in
# command-code.sh), so a push is found wherever it sits in a chain or inside
# $( ), and the words of the commands chained with it (such as a --base main)
# are not taken as its arguments. The split does not know about quotes: give
# these functions what command_code makes of a command, so that a separator
# in a quoted string does not split, and a heredoc is left out.

# shellcheck source=command-code.sh
source "$(dirname "${BASH_SOURCE[0]}")/command-code.sh"

# Prints the directory reached from $1 by going to $2. Prints $1 when that
# directory can't be found, e.g. because $2 holds a variable; with $3 "unknown"
# it prints nothing then. An empty $1 is a directory that is not known.
_git_push_enter_dir() {
    local from="$1" to="$2" fallback="$1"
    [[ "${3:-}" != unknown ]] || fallback=""
    to="${to//[\"\']/}"
    # shellcheck disable=SC2088  # a literal ~ in the command text
    if [[ "$to" == '~' || "$to" == '~/'* ]]; then
        to="$HOME${to:1}"
    fi
    if [[ -z "$from" ]]; then
        [[ "$to" == /* ]] || return 0
        from=/
    fi
    (cd "$from" 2>/dev/null && CDPATH='' cd -- "$to" 2>/dev/null && pwd) || printf '%s\n' "$fallback"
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
    _find_git push strict "$@"
    GIT_PUSH_ARGS=("${_GIT_ARGS[@]+"${_GIT_ARGS[@]}"}")
    GIT_PUSH_BRANCHES=("${_GIT_BRANCHES[@]+"${_GIT_BRANCHES[@]}"}")
    # shellcheck disable=SC2034  # read by the hook that sources this file
    GIT_PUSH_DIRS=("${_GIT_DIRS[@]+"${_GIT_DIRS[@]}"}")
}

find_git_commits() {
    _find_git commit unknown "$@"
    # shellcheck disable=SC2034  # read by the hook that sources this file
    GIT_COMMIT_BRANCHES=("${_GIT_BRANCHES[@]+"${_GIT_BRANCHES[@]}"}")
}

find_program_dirs() {
    # shellcheck disable=SC2034  # read by the hook that sources this file
    PROGRAM_DIRS=()
    local program="$1" segments="$2" dir="${3:-$PWD}" op segment
    local program_re='^(env[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*([^[:space:]]*/)?'"$program"'([[:space:]]|$)'
    local cd_re='^cd[[:space:]]+(.*[^[:space:])}])'
    local lead_re='^([[:space:]]|[({!]|(then|do|else|exec|command|eval|if|while|until|time)[[:space:]])+'
    segments="${segments//\\$'\n'/ }"
    # a program inside $( ) or backquotes runs too
    for op in '&&' '||' ';' '|' '&' '$(' '`'; do
        segments="${segments//"$op"/$'\n'}"
    done
    while IFS= read -r segment; do
        # without a process for each one: a long command has many
        while [[ "$segment" =~ $lead_re ]]; do segment="${segment:${#BASH_REMATCH[0]}}"; done
        if [[ "$segment" =~ $cd_re ]]; then
            dir="$(_git_push_enter_dir "$dir" "${BASH_REMATCH[1]}")"
        elif [[ "$segment" =~ $program_re ]]; then
            PROGRAM_DIRS+=("$dir")
        fi
    done <<< "$segments"
}

# _find_git <push|commit> <strict|unknown> "<command>" ["<start dir>"]
_find_git() {
    local verb="$1" missing="$2"
    local segments="$3" dir="${4:-$PWD}" switched="" op segment git_dir args branch

    segments="$(simple_commands "$segments")"

    # A git command, optionally behind env, VAR=value assignments and with
    # git's own -C <dir> and -c <name>=<value> options
    local git_re='^(env[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*git(([[:space:]]+-[cC][[:space:]]+[^[:space:]]+)*)[[:space:]]+('"$verb"'|switch|checkout)([[:space:]]|$)'
    local dir_re='[[:space:]]-C[[:space:]]+([^[:space:]]+)'
    local cd_re='^cd[[:space:]]+(.*[^[:space:])}])'
    local lead_re='^([[:space:]]|[({!]|(then|do|else|elif|exec|command|eval|if|while|until|time)[[:space:]])+'

    _GIT_ARGS=()
    _GIT_BRANCHES=()
    _GIT_DIRS=()
    while IFS= read -r segment; do
        # Drop leading whitespace, subshell/group openers and shell keywords
        # without a process for each one: a long command has many
        while [[ "$segment" =~ $lead_re ]]; do segment="${segment:${#BASH_REMATCH[0]}}"; done

        if [[ "$segment" =~ $cd_re ]]; then
            dir="$(_git_push_enter_dir "$dir" "${BASH_REMATCH[1]}" "$missing")"
            continue
        fi
        if [[ ! "$segment" =~ $git_re ]]; then
            continue
        fi

        args="${segment:${#BASH_REMATCH[0]}}"
        op="${BASH_REMATCH[5]}"
        git_dir="$dir"
        if [[ "${BASH_REMATCH[3]}" =~ $dir_re ]]; then
            git_dir="$(_git_push_enter_dir "$dir" "${BASH_REMATCH[1]}" "$missing")"
        fi

        if [[ "$op" == "$verb" ]]; then
            branch="$switched"
            if [[ -z "$branch" && -n "$git_dir" ]]; then
                branch="$(git -C "$git_dir" symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
            fi
            _GIT_ARGS+=("$args")
            _GIT_BRANCHES+=("$branch")
            _GIT_DIRS+=("$git_dir")
        else
            branch="$(_git_push_switched_branch "$git_dir" "$args")"
            switched="${branch:-$switched}"
        fi
    done <<< "$segments"
}
