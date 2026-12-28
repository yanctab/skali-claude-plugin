#!/usr/bin/env bash
# repo-service.sh
# Which service a repo uses for its features, stories and pull requests. The
# repo says so itself, in .skali.json in its main folder:
#
#   {"service": "gitea"}    or    {"service": "github"}
#
# Source it; it defines functions and runs nothing.

# Prints "gitea" or "github" for the repo that folder $1 is in. Prints nothing
# when there is no file, and "invalid" when it says something else.
repo_service() {
    local top file service
    top="$(git -C "${1:-.}" rev-parse --show-toplevel 2> /dev/null)" || return 0
    file="$top/.skali.json"
    [[ -e "$file" ]] || return 0
    service="$(jq -r '.service // empty' "$file" 2> /dev/null)" || service=""
    case "$service" in
        gitea | github) echo "$service" ;;
        *) echo invalid ;;
    esac
}

# Succeeds when git address $1 is on GitHub.
is_github_address() {
    [[ "$1" =~ ^([a-z+]+://)?([^/@]*@)?(www\.|ssh\.)?github\.com[:/] ]]
}
