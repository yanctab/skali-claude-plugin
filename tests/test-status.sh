#!/bin/bash

# Test suite for "skali-work queue list" and the status skill. The queue runs
# against stand-ins for the clients of Gitea and GitHub.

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

mkdir -p "$WORK/bin" "$WORK/gitea"
cat > "$WORK/bin/gt" << 'FAKE'
#!/bin/bash
[[ "$1" == --version ]] && { echo "https://gitea.com/gitea/cli/releases/tag/v1"; exit 0; }
answer() { cat "$WORK/gitea/$1.json" 2> /dev/null || { echo "gt: 404 $2" >&2; exit 1; }; }
IFS=/ read -r _ _ repo _ number <<< "$2"
case "$2" in
    "repos/issues/search?type=pulls&state=open&owner=club&"*) answer search "$2" ;;
    repos/club/*/branches/main) answer "branch-$repo" "$2" ;;
    repos/club/*/pulls/*) answer "pull-$repo-$number" "$2" ;;
    repos/club/*/statuses/*) cat "$WORK/gitea/statuses-$number.json" 2> /dev/null || echo '[[]]' ;;
    *) exit 2 ;;
esac
FAKE
chmod +x "$WORK/bin/gt"

git init -q "$WORK/repo"
git -C "$WORK/repo" remote add origin http://gitea.test/club/app.git
# "pr view" fetches from the origin, which is not there: stop git at once
export GIT_ALLOW_PROTOCOL=file
echo '{"service": "gitea"}' > "$WORK/repo/.skali.json"
queue() {
    (cd "$WORK/repo" && env WORK="$WORK" GITEA_CLI_CONFIG_DIR="$WORK/gt-config" \
        PATH="$WORK/bin:$PATH" "$ROOT/bin/skali-work" queue list 2> "$WORK/notes")
}

# pull <repo> <number> <draft> [<check status> <main it was tested with>]
pull() {
    jq -n --arg url "http://gitea.test/club/$1/pulls/$2" --arg repo "club/$1" --argjson draft "$3" --arg sha "$1$2" \
        '{html_url: $url, state: "open", merged: false, draft: $draft, title: "A title", user: {login: "agent"},
          head: {sha: $sha}, base: {repo: {full_name: $repo}}, body: ""}' > "$WORK/gitea/pull-$1-$2.json"
    [[ -z "${4:-}" ]] ||
        echo "[[{\"id\": 1, \"context\": \"just lint and test\", \"status\": \"$4\", \"description\": \"passed with main $5\"}]]" \
            > "$WORK/gitea/statuses-$1$2.json"
}
# search <repo> <number>...: the open pull requests, as Gitea lists them
search() {
    while [[ $# -gt 0 ]]; do
        jq '{html_url, number: (.html_url | split("/")[-1] | tonumber), repository: {full_name: .base.repo.full_name},
            pull_request: {draft}}' "$WORK/gitea/pull-$1-$2.json"
        shift 2
    done | jq -s '[.]' > "$WORK/gitea/search.json"
}

# main_of <repo> <commit> [<status of its check> [<first word of its description>]]
main_of() {
    echo "{\"name\": \"main\", \"commit\": {\"id\": \"$2\"}}" > "$WORK/gitea/branch-$1.json"
    [[ -z "${3:-}" ]] ||
        echo "[[{\"id\": 1, \"context\": \"just lint and test\", \"status\": \"$3\", \"description\": \"${4:-x} with main $2\"}]]" \
            > "$WORK/gitea/statuses-$2.json"
}
main_row() { grep "^| $1 | main |" <<< "$(queue)"; }

# --- queue list on Gitea ---
echo '[[]]' > "$WORK/gitea/search.json"
check_criterion "without open pull requests the queue says so" '[ "$(queue)" = "No open pull requests." ]'

pull web 3 true
pull app 12 true success main0
pull app 9 true failure main1
pull app 15 false success main1
search app 15 web 3 app 12 app 9
main_of app appmain success
main_of web webmain
table="$(queue)"
expected='| Repo | Pull request | State | Check | Conflicts |
|---|---|---|---|---|
| app | main |  | passed |  |
| app | [#15](http://gitea.test/club/app/pulls/15) | ready | passed | unknown |
| app | [#9](http://gitea.test/club/app/pulls/9) | draft | failed | unknown |
| app | [#12](http://gitea.test/club/app/pulls/12) | draft | passed | unknown |
| web | main |  | not-run |  |
| web | [#3](http://gitea.test/club/web/pulls/3) | draft | not-run | unknown |'
check_criterion "the queue is one table, grouped by repo, with each check and its conflicts" \
    '[ "$table" = "$expected" ]'
main_of web webmain failure
check_criterion "a repo whose main check failed says so" '[ "$(main_row web)" = "| web | main |  | failed |  |" ]'
main_of web webmain pending
check_criterion "and one whose main check runs" '[ "$(main_row web)" = "| web | main |  | running |  |" ]'
main_of web webmain error stopped
check_criterion "and one whose main check was stopped" '[ "$(main_row web)" = "| web | main |  | stopped |  |" ]'
main_of web newer
check_criterion "it is the check of main's newest commit, not of an earlier one" \
    '[ "$(main_row web)" = "| web | main |  | not-run |  |" ]'
rm "$WORK/gitea/branch-web.json"
table="$(queue)"
check_criterion "a main that cannot be read is unknown, with the reason, and the rest is shown" \
    'grep -qF "| web | main |  | unknown |  |" <<< "$table" && grep -q "404" "$WORK/notes" &&
     grep -qF "[#3]" <<< "$table"'
main_of web webmain

rm "$WORK/gitea/pull-app-9.json"
table="$(queue)"
check_criterion "a check that cannot be read is unknown, with the reason, and the rest is shown" \
    'grep -qF "| app | [#9](http://gitea.test/club/app/pulls/9) | draft | unknown | unknown |" <<< "$table" &&
     grep -q "404" "$WORK/notes" && [ "$(wc -l <<< "$table")" -eq 8 ]'

# --- GitHub ---
cat > "$WORK/bin/gh" << 'FAKE'
#!/bin/bash
[[ "$1 $2" == "search prs" && "$*" != *"--owner club"* ]] && exit 2
while [[ $# -gt 0 ]]; do
    case "$1" in
        --jq) filter="$2"; shift ;;
        search) what=search; shift ;;
        view) what=view; url="$2"; shift ;;
        api) what=main ;;
        name=*) repo="${1#name=}" ;;
    esac
    shift
done
case "$what" in
    search) cat "$WORK/search.json" ;;
    view) jq -r "$filter" "$WORK/view-${url##*/}.json" ;;
    main) jq -r "$filter" "$WORK/main-$repo.json" ;;
esac
FAKE
chmod +x "$WORK/bin/gh"
echo '{"service": "github"}' > "$WORK/repo/.skali.json"
git -C "$WORK/repo" remote set-url origin git@github.com:club/app.git
hub=https://github.com/club/app/pull
echo "[{\"url\": \"$hub/30\", \"number\": 30, \"isDraft\": true, \"repository\": {\"name\": \"app\"}}]" > "$WORK/search.json"
jq -n --arg url "$hub/30" '{url: $url, title: "t", body: "", author: {login: "bot"}, state: "OPEN", isDraft: true,
    headRefOid: "abc", mergeable: "MERGEABLE", statusCheckRollup: [{status: "IN_PROGRESS"}]}' > "$WORK/view-30.json"
# on_main <state of the CI of main's newest commit, or null>
on_main() {
    jq -n --argjson state "$1" '{data: {repository: {ref: {target:
        {statusCheckRollup: (if $state == null then null else {state: $state} end)}}}}}' > "$WORK/main-app.json"
}
for pair in '"SUCCESS" passed' '"FAILURE" failed' '"ERROR" failed' '"PENDING" running' 'null not-run'; do
    read -r state verdict <<< "$pair"
    on_main "$state"
    check_criterion "on GitHub main with CI $state is $verdict" '[ "$(main_row app)" = "| app | main |  | $verdict |  |" ]'
done
check_criterion "on GitHub it shows the open pull requests of the owner, with their CI" \
    '[ "$(queue | tail -n 1)" = "| app | [#30]($hub/30) | draft | running | no |" ]'

# --- the status skill ---
cd "$ROOT" || exit 1
skill=skills/status/SKILL.md
command=commands/status.md
# the text of a file on one line, so that a phrase may wrap
says() { tr -s '\n ' ' ' < "$1" | grep -qF -- "$2"; }

check_criterion "the command includes the skill" "[ -f $command ] && grep -qF '$skill' $command"
check_criterion "Claude may invoke the command itself" "[ -f $command ] && ! grep -q 'disable-model-invocation' $command"
check_criterion "the parts are one list of skills: the PRDs, the sessions, the open pull requests, in that order" \
    '[ "$(grep "^- \`skali:" "$skill")" = "- \`skali:list-prds\`
- \`skali:list-sessions\`
- \`skali:list-queue\`" ]'
check_criterion "it runs no command of its own, so adding a part is one line" \
    "[ -f $skill ] && ! grep -qE 'skali-work (feature|session|queue) list' $skill $command"
for f in $skill $command; do
    check_criterion "$f may only load skills" "grep -qx 'allowed-tools: Skill' $f"
    # a model of its own would stay for the rest of the orchestrator's turn
    check_criterion "$f keeps the model of the session" "grep -qx 'model: inherit' $f"
done
check_criterion "it says that more goes in as a skill of its own" \
    "says $skill 'make a skill of its own for it and add it as one line to this list'"

# --- the list-queue skill ---
queue_skill=skills/list-queue/SKILL.md
queue_command=commands/list-queue.md
check_criterion "the list-queue skill runs the queue" "[ -f $queue_skill ] && grep -qF 'skali-work queue list' $queue_skill"
check_criterion "the list-queue command includes the skill" "[ -f $queue_command ] && grep -qF '$queue_skill' $queue_command"
check_criterion "Claude may invoke the list-queue command itself" \
    "[ -f $queue_command ] && ! grep -q 'disable-model-invocation' $queue_command"
for f in $queue_skill $queue_command; do
    check_criterion "$f runs on haiku with low effort and only the queue" \
        "grep -qx 'model: haiku' $f && grep -qx 'effort: low' $f && grep -qx 'allowed-tools: Bash(skali-work queue list)' $f"
done
check_criterion "the list-queue skill shows the table without details" \
    "[ -f $queue_skill ] && says $queue_skill 'Print the table exactly as received' && says $queue_skill 'Add no details'"

# Text written between two tool calls may never reach the developer, so the
# tables have to be in the answer that ends the turn.
check_criterion "it writes nothing until every part has run" \
    "says $skill 'Write nothing to the developer until the last one has run'"
check_criterion "then it writes one answer with every table in full" \
    "says $skill 'Then write one answer with the table of every part, in the order of the list, each in full'"
check_criterion "a skill's own wish to print its table does not end the status" \
    "says $skill 'A skill that says to print its table means its place in this answer'"
check_criterion "the skill shows the tables as the skills do, without details" \
    "[ -f $skill ] && says $skill 'as its skill says' && says $skill 'Add no details'"
orchestrate=skills/orchestrate/SKILL.md
check_criterion "the orchestrator shows the status with the status skill" \
    "says $orchestrate 'For the status tables, load \`skali:status\`' && ! grep -qF '| Session | PRD | Now |' $orchestrate"
for f in $orchestrate commands/orchestrate.md; do
    check_criterion "$f may read the open pull requests by repo" "grep '^allowed-tools:' $f | grep -qF 'Bash(skali-work queue list)'"
done

# --- the outcomes of a check ---
outcomes='`passed`, `running`, `failed`, `stopped` or `not-run`'
for f in README.md skills/list-queue/SKILL.md; do
    check_criterion "$f lists the outcomes of a check" 'says $f "$outcomes"'
done

# --- no order of checks ---
for f in $queue_skill $queue_command $skill $command $orchestrate README.md bin/skali-work; do
    check_criterion "$f does not call the pull requests a check queue, or give an order of checks" \
        "! tr -s '\\n# ' ' ' < $f | grep -qiE 'check queue|order they get their check'"
done
check_criterion "the list-queue skill describes the table: by repo, with check, conflicts and main" \
    "says $queue_skill 'grouped by repo' && says $queue_skill 'conflicts (\"yes\", \"no\" or \"unknown\")' &&
     says $queue_skill \"main's newest commit\""

# --- the README ---
check_criterion "the README lists the commands" \
    "grep -qF '| \`/skali:status\` |' README.md && grep -qF '| \`/skali:list-queue\` |' README.md"
check_criterion "and describes the three tables and the table by repo" \
    "says README.md '**\`/skali:status\`**' && says README.md '**\`/skali:list-queue\`**' && says README.md 'calls \`list-prds\`, \`list-sessions\` and \`list-queue\`' &&
     says README.md 'grouped by repo' && says README.md 'conflicts (\"yes\", \"no\" or \"unknown\")' &&
     says README.md \"main's newest commit\""
check_criterion "and says that the orchestrator uses it" "says README.md 'It shows the status with \`/skali:status\`'"
check_criterion "and that it works on GitHub and on Gitea" "says README.md '\`list-sessions\`, \`list-queue\`, \`status\`,'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All status tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
