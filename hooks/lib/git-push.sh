#!/usr/bin/env bash
# git-push.sh
# Finds the git push invocations in a Bash tool command, for hooks that
# gate on a push. Source it; it defines one function and runs nothing.
#
#   find_git_pushes "<command>"
#
# Sets GIT_PUSH_ARGS to one entry per git push in the command: the words
# after "push", up to the end of that simple command. A push with no
# arguments gives an empty entry, so ${#GIT_PUSH_ARGS[@]} counts pushes.
#
# The command is split at &&, ||, ;, |, & and line breaks, so a push is
# found wherever it sits in a chain, and the words of the commands chained
# with it (such as gh pr create --base main) are not taken as its arguments.

find_git_pushes() {
    local segments="$1" op segment
    for op in '&&' '||' ';' '|' '&'; do
        segments="${segments//"$op"/$'\n'}"
    done

    # A git push, optionally behind env, VAR=value assignments or git -C <dir>
    local push_re='^(env[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+push([[:space:]]|$)'

    GIT_PUSH_ARGS=()
    while IFS= read -r segment; do
        # Drop leading whitespace, subshell/group openers and shell keywords
        segment="$(printf '%s' "$segment" | sed -E 's/^([[:space:]]|[({!]|(then|do|else|exec|command)[[:space:]])*//')"
        if [[ "$segment" =~ $push_re ]]; then
            GIT_PUSH_ARGS+=("${segment:${#BASH_REMATCH[0]}}")
        fi
    done <<< "$segments"
}
