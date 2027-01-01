#!/bin/bash

# Test: "skali-work pr check" reads main and the pull request's commit from
# refs of its own, and "check main" lints and tests main itself. The repo and its origin are real; gt, just and the way to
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
    "api -X POST repos/club/app/statuses/"*) # also on which commit, under which name
        body="$(cat)"
        echo "${4##*/} $(jq -r .context <<< "$body")" >> "$WORK/names"
        jq -r '"\(.state): \(.description)"' <<< "$body" >> "$WORK/statuses" ;;
    *) echo "unexpected: gt $*" >&2; exit 1 ;;
esac
FAKE
# just fails at the step $FAIL_STEP, and sends the signal $STOP to the whole
# run. It needs the files of the submodules.
# The repo has a recipe ready when $READY is set; it fails when $READY is "fail".
# The folder that the check is run from has no justfile when $JUSTFILE is "none",
# and one without any recipe when it is "empty".
cat > "$WORK/bin/just" << 'FAKE'
#!/bin/bash
case "$1" in
    --summary)
        [[ "${JUSTFILE:-}" != none ]] || { echo "error: no justfile found" >&2; exit 1; }
        [[ "${JUSTFILE:-}" != empty ]] || { echo "justfile contains no recipes" >&2; echo; exit; }
        echo "lint ${READY:+ready }test"
        exit ;;
    ready)
        echo ready >> "$WORK/ready"
        [[ "${READY:-}" != fail ]] || { echo "postgres: missing: run 'just up'"; exit 1; }
        exit ;;
esac
if [[ -n "${STOP:-}" ]]; then
    trap 'exit 130' INT # as the real just: it catches SIGINT and exits by itself
    kill "-$STOP" 0
fi
[[ ! -f .gitmodules || -f part/inside ]] || { echo "the submodule is not there"; exit 1; }
# the pid of the check that runs this step: bash may stand between the two as a
# subshell of it
pid=$PPID
while parent="$(awk '/^PPid:/ {print $2}' "/proc/$pid/status")" && grep -qa bin/skali-work "/proc/$parent/cmdline"; do
    pid=$parent
done
echo "$pid" >> "$WORK/pids"
# gone without a word, as after a crash: it cannot take itself off the list
[[ -z "${KILL_CHECK:-}" ]] || kill -KILL "$pid"
# a check that goes on while the file $GATE is there
while [[ -n "${GATE:-}" && -e "$GATE" ]]; do sleep 0.1; done
# what "check running" says while this check runs, or while one in the clone
# $NESTED runs during its lint
if [[ -n "${NESTED:-}" ]]; then
    [[ "$1" != lint ]] || (cd "$NESTED" && NESTED="" "$ROOT/bin/skali-work" check main > /dev/null) || exit
elif [[ -n "${LISTED:-}" ]]; then
    (cd "$WORK/repo" && "$ROOT/bin/skali-work" check running > "$LISTED")
fi
[[ "$1" != "${FAIL_STEP:-}" ]] || { echo "the $1 step broke"; exit 1; }
FAKE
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
# as Claude Code does after Esc: SIGKILL, while the folder is being removed
if [[ -n "${KILL_AT_REMOVE:-}" && " $* " == *" worktree remove "* ]]; then
    kill -KILL "$PPID"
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

export WORK ROOT REAL_GIT GIT_SSH_COMMAND="$WORK/bin/ssh" GIT_SSH_VARIANT=simple
# the checks of this test are registered here, not among those of the machine
export XDG_DATA_HOME="$WORK/data"
work() {
    : > "$WORK/statuses"
    : > "$WORK/names"
    # shellcheck disable=SC2086
    (cd "$WORK/repo" && ${WRAP:-} env PATH="$WORK/bin:$PATH" OTHER_FETCH="${OTHER_FETCH:-}" \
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

# check main
passed_main="passed: main of club/app, commit $main_commit"
main_passing() {
    [ "$(work check main)" = "$passed_main" ] &&
        [ "$(cat "$WORK/statuses")" = "pending: running with main $main_commit
success: passed with main $main_commit" ] &&
        [ "$(sort -u "$WORK/names")" = "$main_commit just lint and test" ]
}
on_branch other
check_criterion "check main writes pending and then success on main's newest commit" 'main_passing'

log="$(realpath "$WORK/repo/.git")/skali-check-test.log"
export FAIL_STEP=test
check_criterion "a failing check main writes failure, names the log and exits non-zero" \
    '! work check main && grep -q "just test failed on main of club/app.*All output: $log" "$WORK/notes" &&
     grep -q "the test step broke" "$log" && [ "$(tail -n 1 "$WORK/statuses")" = "failure: failed in just test with main $main_commit" ]'
unset FAIL_STEP

# stopped half-way, by a signal to its whole process group. The shell that runs
# this test may ignore SIGINT, so it is set back.
stopped() { # <exit status> <skali-work arguments>...
    local want="$1" code=0
    shift
    work "$@" || code=$?
    [ "$code" -eq "$want" ] &&
        [ "$(tail -n 1 "$WORK/statuses")" = "error: stopped with main $main_commit" ] &&
        [ "$(repo worktree list | wc -l)" -eq 1 ] && [ -z "$(repo for-each-ref refs/skali-check)" ]
}
export WRAP="setsid --wait env --default-signal=INT,TERM,HUP"
seed push -qf "$WORK/origin.git" topic:refs/pull/1/head
for stop in INT:130 TERM:143 HUP:129; do
    export STOP="${stop%:*}"
    check_criterion "a check main stopped with SIG$STOP writes that it was stopped and leaves nothing" \
        'stopped ${stop#*:} check main'
    check_criterion "and so does a pr check" 'stopped ${stop#*:} pr check "$url"'
done
# its empty temporary folder stays, so it goes in ours
export STOP=TERM KILL_AT_REMOVE=yes TMPDIR="$WORK"
check_criterion "a stopped check killed while it removes its folder has written that and left no refs" \
    'stopped 137 check main'
unset STOP KILL_AT_REMOVE TMPDIR WRAP

# held as "pr check" holds it, by another run in this clone
exec 8> "$WORK/repo/.git/skali-check.lock"
flock 8
export WRAP="timeout 2"
check_criterion "check main waits for the lock that pr check takes" \
    '! work check main && [ ! -s "$WORK/statuses" ] && [ ! -s "$WORK/notes" ]'
exec 8>&-
check_criterion "and runs when the lock is free" 'main_passing'
unset WRAP

# GitHub has CI for its main, and a folder outside a clone has no main
"$REAL_GIT" init -q "$WORK/hub"
"$REAL_GIT" -C "$WORK/hub" remote add origin git@github.com:club/app.git
echo '{"service": "github"}' > "$WORK/hub/.skali.json"
mkdir "$WORK/plain"
refused() { # <folder> <why>
    : > "$WORK/statuses"
    ! (cd "$1" && env PATH="$WORK/bin:$PATH" GIT_CEILING_DIRECTORIES="$WORK" "$ROOT/bin/skali-work" check main \
        2> "$WORK/notes") && grep -q "$2" "$WORK/notes" && [ ! -s "$WORK/statuses" ]
}
check_criterion "check main is refused in a clone of a GitHub repo" \
    'refused "$WORK/hub" "on GitHub its CI checks main"'
check_criterion "and outside a clone" 'refused "$WORK/plain" "not in a git repo"'

check_criterion "the usage text describes check main" \
    '"$ROOT/bin/skali-work" 2>&1 | grep -q "^skali-work check main  *[a-z]"'
check_criterion "and so does the README" 'grep -q "skali-work check main" "$ROOT/README.md"'
check_criterion "the README describes check running" 'grep -q "skali-work check running" "$ROOT/README.md"'
check_criterion "and check wait" 'grep -q "skali-work check wait" "$ROOT/README.md"'
check_criterion "and hold, release and the exit code" \
    'grep -q "skali-work check hold" "$ROOT/README.md" && grep -q "skali-work check release" "$ROOT/README.md" &&
     grep -q "exit with 4" "$ROOT/README.md"'

check_criterion "and the machine gate with its exit code" \
    'grep -q "just ready" "$ROOT/README.md" && grep -q "the machine is not ready" "$ROOT/README.md" &&
     grep -q "exit with 5" "$ROOT/README.md"'

# check running
header=$'| Pid | Repo | Commit |\n|---|---|---|'
export LISTED="$WORK/listed" XDG_DATA_HOME="$WORK/running" # none of the checks above
: > "$WORK/pids"
check_criterion "check running lists a running check with its pid, repo and commit" \
    'work pr check "$url" > /dev/null && [ "$(cat "$LISTED")" = "$header
| $(sort -u "$WORK/pids") | club/app | $pull_commit |" ]'

"$REAL_GIT" init -q "$WORK/repo2"
"$REAL_GIT" -C "$WORK/repo2" remote add origin git@gitea.localhost:club/app.git
cp "$WORK/repo/.skali.json" "$WORK/repo2/"
export XDG_DATA_HOME="$WORK/two" NESTED="$WORK/repo2"
: > "$WORK/pids"
both_listed() { # the pr check here, and the check main that runs in the other clone
    local pids
    work pr check "$url" > /dev/null &&
        mapfile -t pids < <(uniq "$WORK/pids") &&
        [ "$(wc -l < "$LISTED")" -eq 4 ] &&
        grep -qx "| ${pids[0]} | club/app | $pull_commit |" "$LISTED" &&
        grep -qx "| ${pids[1]} | club/app | $main_commit |" "$LISTED"
}
check_criterion "checks in two clones are both listed" 'both_listed'
unset LISTED NESTED

export XDG_DATA_HOME="$WORK/ended"
ends() { # <the last status>: of a check main, which is then no longer listed
    work check main > /dev/null || true
    [[ "$(tail -n 1 "$WORK/statuses")" == "$1 with main $main_commit" ]] &&
        [ "$(work check running)" = "No checks are running." ]
}
check_criterion "a check that passed is no longer listed" 'ends "success: passed"'
export FAIL_STEP=test
check_criterion "nor one that failed" 'ends "failure: failed in just test"'
unset FAIL_STEP
export WRAP="setsid --wait env --default-signal=INT,TERM,HUP" STOP=TERM
check_criterion "nor one that was stopped half-way" 'ends "error: stopped"'
unset WRAP STOP

# its temporary folder stays, so it goes in ours
export XDG_DATA_HOME="$WORK/killed" KILL_CHECK=yes TMPDIR="$WORK"
killed() { # a check main in the other clone, whose process is killed
    local code=0
    (cd "$WORK/repo2" && env PATH="$WORK/bin:$PATH" "$ROOT/bin/skali-work" check main > /dev/null 2>&1) || code=$?
    [ "$code" -eq 137 ] && [ "$(work check running)" = "No checks are running." ]
}
check_criterion "a check whose process is gone is not listed" 'killed'
unset KILL_CHECK TMPDIR

# check hold
export XDG_DATA_HOME="$WORK/held"
refused_as_held() { # <skali-work arguments>...: with its own code, and no status
    local code=0
    work "$@" || code=$?
    [ "$code" -eq 4 ] && grep -q "checks are held" "$WORK/notes" && [ ! -s "$WORK/statuses" ]
}
work check hold > /dev/null || true
check_criterion "a held pr check says so, exits with 4 and writes no status" 'refused_as_held pr check "$url"'
check_criterion "and so does check main" 'refused_as_held check main'
export XDG_DATA_HOME="$WORK/stays"
# in a session of its own, which is gone when the check starts
(cd "$WORK/repo" && setsid --wait env PATH="$WORK/bin:$PATH" "$ROOT/bin/skali-work" check hold > /dev/null)
check_criterion "the hold stays after the process that set it has exited" 'refused_as_held check main'
work check release > /dev/null || true
check_criterion "after check release a pr check runs again" 'passing'
check_criterion "and so does check main" 'main_passing'
export XDG_DATA_HOME="$WORK/data" # not held

# the machine gate
export READY=fail
refused_as_not_ready() { # <skali-work arguments>...: with its own code, and no status
    local code=0
    work "$@" || code=$?
    [ "$code" -eq 5 ] && grep -qx "skali-work: the machine is not ready: postgres: missing: run 'just up'" "$WORK/notes" &&
        [ ! -s "$WORK/statuses" ] && [ "$(repo worktree list | wc -l)" -eq 1 ] &&
        [ "$(work check running)" = "No checks are running." ]
}
check_criterion "a pr check on a machine that is not ready says why, exits with 5 and writes no status" \
    'refused_as_not_ready pr check "$url"'
check_criterion "and so does check main" 'refused_as_not_ready check main'
export READY=pass
ready_first() { # <passing or main_passing>
    : > "$WORK/ready"
    "$1" && [ -s "$WORK/ready" ]
}
check_criterion "a pr check runs as usual when the recipe ready passes" 'ready_first passing'
check_criterion "and so does check main" 'ready_first main_passing'
unset READY
: > "$WORK/ready"
check_criterion "a repo without the recipe ready is checked without it" 'passing && main_passing && [ ! -s "$WORK/ready" ]'
quiet_check() { # <passing or main_passing>: nothing that "just" printed
    "$1" && [ ! -s "$WORK/notes" ]
}
export JUSTFILE=none
check_criterion "a pr check from a folder without a justfile runs and prints no error" 'quiet_check passing'
check_criterion "and so does check main" 'quiet_check main_passing'
JUSTFILE=empty
check_criterion "a justfile without any recipe prints nothing either" 'quiet_check passing'
export JUSTFILE=""
check_criterion "nor does one with recipes but not ready" 'quiet_check passing'
unset JUSTFILE

# check wait
export XDG_DATA_HOME="$WORK/waited"
waits_for_the_check() { # a check main in the other clone, which the gate holds open
    local check waiting code=0
    : > "$WORK/pids"
    touch "$WORK/gate"
    (cd "$WORK/repo2" && exec env PATH="$WORK/bin:$PATH" GATE="$WORK/gate" "$ROOT/bin/skali-work" check main \
        > /dev/null 2>&1) &
    check=$!
    while [ ! -s "$WORK/pids" ] && kill -0 "$check" 2> /dev/null; do sleep 0.1; done
    (cd "$WORK/repo" && exec timeout 30 "$ROOT/bin/skali-work" check wait > /dev/null 2>&1) &
    waiting=$!
    sleep 2
    kill -0 "$waiting" 2> /dev/null || code=1 # it returned while the check ran
    rm "$WORK/gate"
    wait "$waiting" || code=1
    [ "$(work check running)" = "No checks are running." ] || code=1
    wait "$check" || code=1
    return $code
}
check_criterion "check wait returns only after a running check has ended" 'waits_for_the_check'

returns_at_once() {
    [ "$(cd "$WORK/repo" && timeout 5 "$ROOT/bin/skali-work" check wait)" = "No checks are running." ]
}
export XDG_DATA_HOME="$WORK/none"
check_criterion "check wait returns at once with no checks registered" 'returns_at_once'
export XDG_DATA_HOME="$WORK/gone"
(cd "$WORK/repo2" && env PATH="$WORK/bin:$PATH" KILL_CHECK=yes TMPDIR="$WORK" \
    "$ROOT/bin/skali-work" check main > /dev/null 2>&1) || true
check_criterion "and with only entries whose pid is gone" \
    '[ -n "$(ls "$WORK/gone/skali/checks")" ] && returns_at_once'
# as if the pid of the killed check now belonged to another process: this one
entry="$(echo "$WORK/gone/skali/checks/"*.json)"
jq --argjson pid "$$" '.pid = $pid' "$entry" > "$WORK/gone/skali/checks/$$.json"
rm "$entry"
check_criterion "a killed check whose pid another process has now is not listed" \
    '[ "$(work check running)" = "No checks are running." ]'
check_criterion "and check wait does not wait for it" 'returns_at_once'
export XDG_DATA_HOME="$WORK/older"
mkdir -p "$WORK/older/skali/checks"
echo "{\"pid\": $$, \"repo\": \"club/app\", \"commit\": \"abc\"}" > "$WORK/older/skali/checks/$$.json"
check_criterion "a running check of an older plugin, with no start time, is still listed" \
    '[ "$(work check running)" = "$header
| $$ | club/app | abc |" ]'

# last, since it moves main
"$REAL_GIT" init -q -b main "$WORK/part"
echo inside > "$WORK/part/inside"
"$REAL_GIT" -C "$WORK/part" add inside
"$REAL_GIT" -C "$WORK/part" commit -qm inside
# a submodule that is a folder here
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
seed submodule --quiet add "$WORK/part" part
seed commit -qm part
seed push -q "$WORK/origin.git" main
main_commit="$(seed rev-parse main)"
passed_main="passed: main of club/app, commit $main_commit"
check_criterion "check main brings in the submodules" 'main_passing'
check_criterion "and leaves no folder or refs behind" \
    '[ "$(repo worktree list | wc -l)" -eq 1 ] && [ -z "$(repo for-each-ref refs/skali-check)" ]'

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All check tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
