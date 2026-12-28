#!/usr/bin/env bash
# agents-account.sh
# The GitHub account that agents use: where its login and the maintainer's
# name are stored, what a session must set to use it, and which account a
# session is on. Source it; it defines functions and runs nothing.
#
# The person stores two things, see "The agents' account" in the README:
#   <config>/skali-agents/gh/hosts.yml   gh's own file, with the agents' token
#   <config>/skali-agents/maintainer     the maintainer's GitHub name
# <config> is $XDG_CONFIG_HOME, or ~/.config. The token is never read here:
# gh reads it from its file.

agents_dir() {
    printf '%s\n' "${XDG_CONFIG_HOME:-${HOME:-}/.config}/skali-agents"
}

# Prints $1 when it can be a GitHub login, else nothing.
_agents_login_name() {
    local re='^[A-Za-z0-9][A-Za-z0-9_-]*(\[bot\])?$'
    [[ "$1" =~ $re ]] && printf '%s\n' "$1"
    return 0
}

# Prints the maintainer's GitHub name, or nothing when it is not set.
maintainer_name() {
    local file name=""
    file="$(agents_dir)/maintainer"
    [[ -r "$file" ]] || return 0
    read -r name < "$file" || true
    name="${name%$'\r'}"
    _agents_login_name "${name#@}"
}

agents_login_stored() {
    grep -qE '^[[:space:]]*oauth_token:[[:space:]]*[^[:space:]]' "$(agents_dir)/gh/hosts.yml" 2> /dev/null
}

# Prints the shell lines that make gh and git use the stored login. They hold
# no token. git gets its settings as environment variables, so that no file
# of the machine is changed: GitHub over HTTPS whatever the remote says, and
# gh as the only credential helper for it.
_agents_env() {
    local i="${GIT_CONFIG_COUNT:-0}" from
    [[ "$i" =~ ^[0-9]+$ ]] || i=0

    printf 'export GH_CONFIG_DIR=%q\n' "$(agents_dir)/gh"
    echo 'unset GH_TOKEN GITHUB_TOKEN'
    # a refused login fails at once, without a window that asks for a password
    echo "export GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=''"

    _agents_git_config() {
        printf 'export GIT_CONFIG_KEY_%d=%q GIT_CONFIG_VALUE_%d=%q\n' "$i" "$1" "$i" "$2"
        i=$((i + 1))
    }
    for from in git@github.com: github.com: ssh://git@github.com/ \
        ssh://git@github.com:22/ ssh://git@ssh.github.com:443/; do
        _agents_git_config url.https://github.com/.insteadOf "$from"
    done
    # the empty value drops the helpers of the machine
    _agents_git_config credential.https://github.com.helper ""
    _agents_git_config credential.https://github.com.helper '!gh auth git-credential'
    printf 'export GIT_CONFIG_COUNT=%d\n' "$i"
}

# Prints the shell lines that put name $1 and address $2 on commits.
_agents_identity_env() {
    local who
    for who in AUTHOR COMMITTER; do
        printf 'export GIT_%s_NAME=%q GIT_%s_EMAIL=%q\n' "$who" "$1" "$who" "$2"
    done
}

# Prints "<id> <login>" of the account gh is on, or fails.
_agents_api_user() {
    local -a limit=()
    command -v timeout > /dev/null 2>&1 && limit=(timeout 10)
    "${limit[@]+"${limit[@]}"}" gh api user --jq '"\(.id) \(.login)"' 2> /dev/null
}

# Gitea, where skali-factory runs one: `just dev` there logs gt in as the
# agents' account. Sets GITEA_ENV, the shell lines that make gt and git use
# that login, and GITEA_MESSAGE. Both stay empty without a login. Call it
# after account_check: git's settings are numbered, and these come after.
#
# The developer's own git uses SSH with their key. A session goes over http with
# the agents' login instead, whatever the remote says, as for GitHub. The SSH
# port is 2222, or the one that origin names.
gitea_check() {
    local dir="${XDG_CONFIG_HOME:-${HOME:-}/.config}/skali-factory/gt" host name origin user from
    local i="${GIT_CONFIG_COUNT:-0}" ssh_origin='^ssh://([^/@]+@)?([^/:]+)(:[0-9]+)?/'
    GITEA_ENV="" GITEA_MESSAGE=""
    [[ -r "$dir/hosts.yml" ]] || return 0
    [[ "$i" =~ ^[0-9]+$ ]] || i=0
    origin="$(git remote get-url origin 2> /dev/null)" || origin=""

    GITEA_ENV="$(printf 'export GITEA_CLI_CONFIG_DIR=%q' "$dir")"
    while read -r host; do
        # the empty value drops the helpers of the machine
        GITEA_ENV+=$'\n'"$(printf 'export GIT_CONFIG_KEY_%d=%q GIT_CONFIG_VALUE_%d=%q' \
            "$i" "credential.$host.helper" "$i" "")"
        GITEA_ENV+=$'\n'"$(printf 'export GIT_CONFIG_KEY_%d=%q GIT_CONFIG_VALUE_%d=%q' \
            "$((i + 1))" "credential.$host.helper" "$((i + 1))" '!gt auth git-credential')"
        i=$((i + 2))
        name="${host#*://}"
        name="${name%%:*}"
        local -a over_ssh=("ssh://git@$name:2222/")
        if [[ "$origin" =~ $ssh_origin && "${BASH_REMATCH[2]}" == "$name" ]]; then
            [[ "${BASH_REMATCH[0]}" == "${over_ssh[0]}" ]] || over_ssh+=("${BASH_REMATCH[0]}")
            origin="$host/${origin#"${BASH_REMATCH[0]}"}"
        fi
        for from in "${over_ssh[@]}"; do
            GITEA_ENV+=$'\n'"$(printf 'export GIT_CONFIG_KEY_%d=%q GIT_CONFIG_VALUE_%d=%q' \
                "$i" "url.$host/.insteadOf" "$i" "$from")"
            i=$((i + 1))
        done
        if [[ "$origin" == "$host"/* ]]; then
            user="$(sed -nE 's/^[[:space:]]+user:[[:space:]]*([A-Za-z0-9._-]+).*/\1/p' "$dir/hosts.yml" | head -n 1)"
            GITEA_MESSAGE="This repo is on Gitea ($host), where the session works as '$user'. Use skali-work for features, stories and pull requests, not gh."
        fi
    done < <(sed -nE 's#^[[:space:]]+"?(https?://[^"[:space:]]+[^":[:space:]])"?:[[:space:]]*$#\1#p' "$dir/hosts.yml")
    GITEA_ENV+=$'\n'"$(printf 'export GIT_CONFIG_COUNT=%d' "$i")"
}

# Looks at which account a session is on, and switches the calling shell to
# the agents' login when one is stored. Sets:
#   ACCOUNT_ENV      shell lines that switch a session, empty without a login
#   ACCOUNT_STATUS   0 the agents' account, 1 the maintainer's account,
#                    2 something is left to set up
#   ACCOUNT_MESSAGE  what to tell the developer
account_check() {
    local maintainer stored=false user="" id="" login="" problems=""
    maintainer="$(maintainer_name)"
    ACCOUNT_ENV=""
    ACCOUNT_STATUS=2

    if agents_login_stored; then
        stored=true
        ACCOUNT_ENV="$(_agents_env)"
        eval "$ACCOUNT_ENV"
    else
        problems+="The agents' GitHub login is not stored on this machine, so gh and git use your own. "
    fi
    if [[ -z "$maintainer" ]]; then
        problems+="The maintainer's name is not set: new issues are left unassigned and the account cannot be checked. "
    fi

    if $stored || [[ -n "$maintainer" ]]; then
        user="$(_agents_api_user)" || user=""
        if [[ "$user" =~ ^([0-9]+)\ (.+)$ ]]; then
            id="${BASH_REMATCH[1]}"
            login="$(_agents_login_name "${BASH_REMATCH[2]}")"
        fi
    fi

    if $stored; then
        local name="$login" email="$id+$login@users.noreply.github.com"
        if [[ -z "$login" ]]; then
            problems+="GitHub did not accept the agents' login: the token is removed or expired, or there is no network. "
            # never commit under the machine's own name
            name="$(sed -nE 's/^[[:space:]]+user:[[:space:]]*([^[:space:]]+).*/\1/p' "$(agents_dir)/gh/hosts.yml" 2> /dev/null)"
            name="$(_agents_login_name "${name%%$'\n'*}")"
            email="$name@users.noreply.github.com"
        fi
        if [[ -n "$name" ]]; then
            ACCOUNT_ENV+=$'\n'"$(_agents_identity_env "$name" "$email")"
        fi
    fi

    local guide="See \"The agents' account\" in the README of the skali plugin."
    if [[ -n "$maintainer" && -n "$login" && "${login,,}" == "${maintainer,,}" ]]; then
        ACCOUNT_STATUS=1
        ACCOUNT_MESSAGE="Warning: this session is on the maintainer's account ($login). $problems$guide"
    elif [[ -n "$problems" ]]; then
        ACCOUNT_MESSAGE="GitHub account for agents: $problems$guide"
    else
        ACCOUNT_STATUS=0
        ACCOUNT_MESSAGE="This session uses the GitHub account $login for gh and git, not the maintainer's."
    fi
}
