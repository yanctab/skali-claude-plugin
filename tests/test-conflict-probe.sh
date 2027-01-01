#!/bin/bash

# Test: on Gitea, "skali-work pr view" asks git whether a pull request still
# merges cleanly with the current main, and "pr ready" goes by that. The repos
# and their origin are real; gt and the way to the origin are stand-ins.

ROOT="$(pwd)"
ERRORS=0
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

check_criterion() {
    if eval "$2"; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        ERRORS=$((ERRORS + 1))
    fi
}

export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

mkdir -p "$WORK/bin"
# gt answers from files and writes down what it is asked to do
cat > "$WORK/bin/gt" << 'FAKE'
#!/bin/bash
case "$*" in
    --version) echo "https://gitea.com/gitea/cli/ stand-in" ;;
    "api repos/club/app/pulls/1") cat "$WORK/pull.json" ;;
    "api repos/club/app/pulls/2") cat "$WORK/pull-2.json" ;;
    "api repos/club/web/pulls/3") cat "$WORK/pull-3.json" ;;
    "api repos/issues/search?type=pulls&state=open&owner=club&"*) cat "$WORK/search.json" ;;
    "api repos/club/app/statuses/"*" --paginate --slurp") jq -s . "$WORK/statuses.json" ;;
    "api repos/club/web/statuses/"*" --paginate --slurp") echo '[[]]' ;;
    "pr ready "*) echo "$*" >> "$WORK/calls" ;;
    "api user --jq .login") echo bot ;;
    "api orgs/club/teams"*) ;;
    *) echo "unexpected: gt $*" >&2; exit 1 ;;
esac
FAKE
# the origin looks like a Gitea over SSH and is a folder here
cat > "$WORK/bin/ssh" << 'FAKE'
#!/bin/bash
exec git-upload-pack "$WORK/origin.git"
FAKE
chmod +x "$WORK/bin/"*

git init -q --bare -b main "$WORK/origin.git"
git init -q -b main "$WORK/seed"
seed() { git -C "$WORK/seed" "$@"; }
commit() { # <file> <line>
    echo "$2" > "$WORK/seed/$1"
    seed add "$1"
    seed commit -qm "$2"
}
commit shared base
seed checkout -qb clean
commit added "a file of its own"
seed checkout -qb clash main
commit shared "the pull request's line"
seed checkout -q main
old_main="$(seed rev-parse main)"
commit shared "main's line"
seed push -q "$WORK/origin.git" main clean clash
main_commit="$(seed rev-parse main)"

export WORK GIT_SSH_COMMAND="$WORK/bin/ssh" GIT_SSH_VARIANT=simple
clone() { # <folder> <name of the repo on the service>
    git init -q "$WORK/$1"
    git -C "$WORK/$1" remote add origin "git@gitea.localhost:club/$2.git"
    echo '{"service": "gitea"}' > "$WORK/$1/.skali.json"
}
clone app app
clone other other

folder=app
work() {
    : > "$WORK/calls"
    (cd "$WORK/$folder" && env PATH="$WORK/bin:$PATH" HOME="$WORK/home" XDG_CONFIG_HOME="$WORK/home/.config" \
        "$ROOT/bin/skali-work" "$@" 2> "$WORK/notes")
}
url=http://gitea.localhost:3000/club/app/pulls/1
pull() { # <commit>: the pull request has this commit, on the service and in the origin
    git -C "$WORK/origin.git" update-ref refs/pull/1/head "$(seed rev-parse "$1")"
    jq -n --arg sha "$(seed rev-parse "$1")" --arg url "$url" '{title: "t", body: "b", html_url: $url, state: "open",
        merged: false, draft: true, user: {login: "bot"}, head: {sha: $sha}, base: {repo: {full_name: "club/app"}}}' \
        > "$WORK/pull.json"
}
check() { # <state> <description>: the status that "pr check" wrote on the commit
    jq -n --arg state "$1" --arg text "$2" \
        '[{id: 1, context: "just lint and test", status: $state, description: $text}]' > "$WORK/statuses.json"
}
view() { work pr view "$url" | jq -r "$1"; }

check success "passed with main $old_main"

# --- the probe ---
pull clean
check_criterion "a draft that merges cleanly with a main that moved on has no conflicts" '[ "$(view .conflicts)" = no ]'
pull clash
check_criterion "one that changes the same lines as a later commit of main has" '[ "$(view .conflicts)" = yes ]'
pull clean
folder=other
check_criterion "in a clone of another repo it is unknown" '[ "$(view .conflicts)" = unknown ]'
folder=app
jq '.head.sha = "0123456789012345678901234567890123456789"' "$WORK/pull.json" > "$WORK/new.json"
mv "$WORK/new.json" "$WORK/pull.json"
check_criterion "a commit that cannot be fetched is unknown" '[ "$(view .conflicts)" = unknown ]'
pull clean
git -C "$WORK/origin.git" update-ref -d refs/pull/1/head
check_criterion "and so is a pull request that the origin does not have" \
    '[ "$(view .conflicts)" = unknown ] || { git -C "$WORK/app" for-each-ref; false; }'

echo "somebody else's" > "$WORK/app/.git/FETCH_HEAD"
pull clean
check_criterion "it fetches into refs of its own: FETCH_HEAD stays, and none of them is left" \
    '[ "$(view .conflicts)" = no ] && [ "$(cat "$WORK/app/.git/FETCH_HEAD")" = "somebody else'"'"'s" ] &&
     [ -z "$(git -C "$WORK/app" for-each-ref refs/skali-probe refs/skali-check)" ]'

# --- a passed check stays passed ---
check_criterion "a check that succeeded with an older main is passed" '[ "$(view .checks)" = passed ]'
check_criterion "it says which main the check ran with" '[ "$(view .checked_main)" = "$old_main" ]'
check failure "failed in just test with main $old_main"
check_criterion "also for a check that failed" '[ "$(view .checked_main)" = "$old_main" ]'
echo '[]' > "$WORK/statuses.json"
check_criterion "without a check there is none" '[ "$(view .checked_main)" = null ]'

# --- the other verdicts ---
verdict() { view '"\(.checks) \(.conflicts)"'; }
check failure "failed in just test with main $old_main"
check_criterion "a failed check is failed" '[ "$(verdict)" = "failed no" ]'
check pending "running with main $old_main"
check_criterion "a running one is running" '[ "$(verdict)" = "running no" ]'
check error "stopped with main $old_main"
check_criterion "a stopped one is stopped" '[ "$(verdict)" = "stopped no" ]'
check error "broke with main $old_main"
check_criterion "another error is failed" '[ "$(verdict)" = "failed no" ]'
echo '[]' > "$WORK/statuses.json"
check_criterion "without one it is not-run" '[ "$(verdict)" = "not-run no" ]'
check success "passed with main $old_main"
folder=other
check_criterion "from a clone of another repo the check stays passed" '[ "$(verdict)" = "passed unknown" ]'
folder=app

# --- pr ready ---
check_criterion "a draft that passed on an earlier main and has no conflicts is marked ready" \
    'work pr ready "$url" && grep -qx "pr ready $url" "$WORK/calls"'
not_ready() { # <words of the reason>
    ! work pr ready "$url" && grep -q "$1" "$WORK/notes" && [ ! -s "$WORK/calls" ]
}
check failure "failed in just test with main $old_main"
check_criterion "not when the check failed" 'not_ready failed'
check pending "running with main $old_main"
check_criterion "not while it runs" 'not_ready running'
check error "stopped with main $old_main"
check_criterion "not when the check was stopped" 'not_ready "its checks are \"stopped\""'
echo '[]' > "$WORK/statuses.json"
check_criterion "not without a check" 'not_ready "its checks are \"not-run\""'
check success "passed with main $old_main"
pull clash
check_criterion "not with a conflict" 'not_ready "conflicts with main"'
pull clean
git -C "$WORK/origin.git" update-ref -d refs/pull/1/head
check_criterion "not when git cannot tell" 'not_ready "not known"'
pull clean
folder=other
check_criterion "from a clone of another repo it says where to run it" \
    'not_ready "run it in a clone of club/app, the pull request.s repo"'
folder=app

# --- queue list ---
# a second pull request of app, ready and in conflict, and one of another repo
jq --arg sha "$(seed rev-parse clash)" '.draft = false | .head.sha = $sha
    | .html_url = "http://gitea.localhost:3000/club/app/pulls/2"' "$WORK/pull.json" > "$WORK/pull-2.json"
git -C "$WORK/origin.git" update-ref refs/pull/2/head "$(seed rev-parse clash)"
jq '.html_url = "http://gitea.localhost:3000/club/web/pulls/3" | .base.repo.full_name = "club/web"' \
    "$WORK/pull.json" > "$WORK/pull-3.json"
jq -s '[map({html_url, number: (.html_url | split("/")[-1] | tonumber), repository: {full_name: .base.repo.full_name},
    pull_request: {draft}})]' "$WORK/pull-3.json" "$WORK/pull.json" "$WORK/pull-2.json" > "$WORK/search.json"
table="$(work queue list)"
at=http://gitea.localhost:3000/club
row() { grep -F "[#$1]" <<< "$table"; }
check_criterion "queue list shows each pull request with its repo, number, state, verdict and conflicts" \
    '[ "$(head -n 1 <<< "$table")" = "| Repo | Pull request | State | Check | Conflicts |" ] &&
     [ "$(row 2)" = "| app | [#2]($at/app/pulls/2) | ready | passed | yes |" ] &&
     [ "$(row 1)" = "| app | [#1]($at/app/pulls/1) | draft | passed | no |" ]'
check_criterion "where the probe cannot run for a repo, its conflicts are unknown" \
    '[ "$(row 3)" = "| web | [#3]($at/web/pulls/3) | draft | not-run | unknown |" ]'

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All conflict probe tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
