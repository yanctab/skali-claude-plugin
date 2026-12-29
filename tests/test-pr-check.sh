#!/bin/bash

# Test: "skali-work pr check" reads main and the pull request's commit from
# refs of its own. The repo and its origin are real; gt, just and the way to
# the origin are stand-ins. The rest of the check needs a real Gitea:
# just test-gitea.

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

REAL_GIT="$(command -v git)"
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

mkdir -p "$WORK/bin"
# gt answers with the pull request and writes down the statuses
cat > "$WORK/bin/gt" << 'FAKE'
#!/bin/bash
case "$*" in
    --version) echo "https://gitea.com/gitea/cli/ stand-in" ;;
    "api repos/club/app/pulls/1") echo '{"state": "open", "base": {"repo": {"full_name": "club/app"}}}' ;;
    "api -X POST repos/club/app/statuses/"*) jq -r '"\(.state): \(.description)"' >> "$WORK/statuses" ;;
    *) echo "unexpected: gt $*" >&2; exit 1 ;;
esac
FAKE
printf '#!/bin/bash\n' > "$WORK/bin/just"
# the origin looks like a Gitea over SSH and is a folder here
cat > "$WORK/bin/ssh" << 'FAKE'
#!/bin/bash
exec git-upload-pack "$WORK/origin.git"
FAKE
# as an agent or an editor would: a plain fetch in the same folder, right
# after each fetch
cat > "$WORK/bin/git" << 'FAKE'
#!/bin/bash
"$REAL_GIT" "$@" || exit
if [[ -n "${OTHER_FETCH:-}" && " $* " == *" fetch "* ]]; then
    "$REAL_GIT" fetch --quiet origin
fi
FAKE
chmod +x "$WORK/bin/"*

"$REAL_GIT" init -q --bare -b main "$WORK/origin.git"
"$REAL_GIT" init -q -b main "$WORK/seed"
seed() { "$REAL_GIT" -C "$WORK/seed" "$@"; }
commit() { # <file>
    echo "$1" > "$WORK/seed/$1"
    seed add "$1"
    seed commit -qm "$1"
}
commit base
seed checkout -qb topic
commit topic
seed checkout -qb other main
commit other
seed checkout -q main
commit newer
seed push -q "$WORK/origin.git" main topic other topic:refs/pull/1/head
main_commit="$(seed rev-parse main)"
pull_commit="$(seed rev-parse topic)"

"$REAL_GIT" init -q "$WORK/repo"
repo() { "$REAL_GIT" -C "$WORK/repo" "$@"; }
repo remote add origin git@gitea.localhost:club/app.git
echo '{"service": "gitea"}' > "$WORK/repo/.skali.json"

export WORK REAL_GIT GIT_SSH_COMMAND="$WORK/bin/ssh" GIT_SSH_VARIANT=simple
work() {
    : > "$WORK/statuses"
    (cd "$WORK/repo" && env PATH="$WORK/bin:$PATH" OTHER_FETCH="${OTHER_FETCH:-}" \
        "$ROOT/bin/skali-work" "$@" 2> "$WORK/notes")
}
on_branch() { # <name>: with its upstream, which a plain fetch puts first in FETCH_HEAD
    repo fetch -q origin
    repo checkout -q -B "$1" "origin/$1"
}

url=http://gitea.localhost:3000/club/app/pulls/1
passed="passed: $url, commit $pull_commit with main $main_commit"
passing() { # the check passes and names the right commits
    [ "$(work pr check "$url")" = "$passed" ] && grep -qx "success: passed with main $main_commit" "$WORK/statuses"
}

on_branch topic
check_criterion "it checks the pull request together with main" 'passing'
OTHER_FETCH=yes
check_criterion "another fetch on the pull request's branch does not make its commit main" 'passing'
on_branch other
check_criterion "another fetch on a third branch swaps neither main nor the commit" 'passing'
OTHER_FETCH=""
check_criterion "it leaves no refs behind" '[ -z "$(repo for-each-ref refs/skali-check)" ]'

seed push -qf "$WORK/origin.git" main:refs/pull/1/head
check_criterion "main and the pull request's commit that are the same are refused, with no status" \
    '! work pr check "$url" && grep -q "both $main_commit" "$WORK/notes" && [ ! -s "$WORK/statuses" ]'
check_criterion "and it leaves no refs behind then either" '[ -z "$(repo for-each-ref refs/skali-check)" ]'

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All pr check tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
