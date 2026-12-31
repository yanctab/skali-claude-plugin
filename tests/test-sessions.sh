#!/bin/bash

# Test suite for "skali-work session" and the list-sessions skill. It runs
# against a stand-in for gt, and keeps the record in a temporary folder: it
# never touches the developer's own.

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

mkdir -p "$WORK/bin" "$WORK/home"
cat > "$WORK/bin/gt" << 'FAKE'
#!/bin/bash
[[ "$1" == --version ]] && { echo "https://gitea.com/gitea/cli/releases/tag/v1"; exit 0; }
answer() { cat "$WORK/gitea/$1.json" 2> /dev/null || { echo "gt: 404 $2" >&2; exit 1; }; }
case "$2" in
    repos/club/plan) echo http://gitea.test/club/plan ;;
    "orgs/club/projects?"*) echo '[[{"id": 1, "title": "Stories"}]]' ;;
    orgs/club/projects/1/columns)
        echo '[[{"id": 1, "title": "Todo"}, {"id": 2, "title": "In progress"}, {"id": 3, "title": "To test"}, {"id": 4, "title": "Done"}]]' ;;
    orgs/club/projects/1/columns/*/issues) answer "column-$(cut -d/ -f6 <<< "$2")" "$2" ;;
    repos/club/plan/issues/*/timeline) n="$(cut -d/ -f5 <<< "$2")"; cat "$WORK/gitea/timeline-$n.json" 2> /dev/null || echo '[[]]' ;;
    repos/club/plan/issues/*) answer "issue-${2##*/}" "$2" ;;
    repos/club/app/pulls/*) answer "pull-${2##*/}" "$2" ;;
    repos/club/app/statuses/*) cat "$WORK/gitea/statuses-${2##*/}.json" 2> /dev/null || echo '[[]]' ;;
    *) exit 2 ;;
esac
FAKE
chmod +x "$WORK/bin/gt"
# Claude Code says which sessions run
cat > "$WORK/bin/claude" << 'FAKE'
#!/bin/bash
[[ "$*" == "agents --json" && -r "$WORK/running.json" ]] || exit 1
cat "$WORK/running.json"
FAKE
chmod +x "$WORK/bin/claude"
running() { printf '%s\n' "$@" | jq -R '{name: .}' | jq -s . > "$WORK/running.json"; }

git init -q "$WORK/repo"
git -C "$WORK/repo" remote add origin http://gitea.test/club/app.git
echo '{"service": "gitea"}' > "$WORK/repo/.skali.json"

record="$WORK/home/.local/share/skali/sessions.json"
work() {
    (cd "$WORK/repo" && env -u XDG_DATA_HOME HOME="$WORK/home" WORK="$WORK" GITEA_CLI_CONFIG_DIR="$WORK/gt-config" \
        PATH="$WORK/bin:$PATH" "$ROOT/bin/skali-work" "$@" 2> "$WORK/notes")
}
recorded() { jq -c "$1" "$record"; }

plan=http://gitea.test/club/plan
pull=http://gitea.test/club/app/pulls

# the work that the sessions are given below
gitea="$WORK/gitea"
mkdir -p "$gitea"
for n in 12 13 14 15 20 146; do echo '{"state": "open"}' > "$gitea/issue-$n.json"; done
echo '{"state": "open"}' > "$gitea/pull-7.json"

# --- set and free ---
check_criterion "set records the story a session works on, in ~/.local/share/skali/" \
    'work session set worker-1 146 && [ "$(recorded ".\"worker-1\"")" = "{\"now\":\"$plan/issues/146\",\"next\":[]}" ]'
check_criterion "and what comes next" \
    'work session set worker-2 "#12" --next 13 "$plan/issues/14" &&
     [ "$(recorded ".\"worker-2\".next")" = "[\"$plan/issues/13\",\"$plan/issues/14\"]" ]'
check_criterion "--next can be given more than once" \
    'work session set worker-2 12 --next 13 --next 15 && [ "$(recorded ".\"worker-2\".next | length")" = 2 ]'
check_criterion "a session can work on a pull request" \
    'work session set worker-3 "$pull/7" && [ "$(recorded ".\"worker-3\".now")" = "\"$pull/7\"" ]'
check_criterion "a new set replaces what the session had" \
    'work session set worker-2 20 && [ "$(recorded ".\"worker-2\"")" = "{\"now\":\"$plan/issues/20\",\"next\":[]}" ]'
check_criterion "free clears it, and leaves the other sessions" \
    'work session free worker-2 && [ "$(recorded "keys")" = "[\"worker-1\",\"worker-3\"]" ]'
check_criterion "free of a session without a record says so, and is no error" \
    'work session free nobody && grep -q "nothing was recorded for nobody" "$WORK/notes"'
before="$(cat "$record")"
refused() { # <arguments of session set...>: exit 2, and the record is as before
    local code=0
    work session set "$@" || code=$?
    [ "$code" -eq 2 ] && [ "$(cat "$record")" = "$before" ]
}
check_criterion "what is no story or pull request is refused" \
    'refused worker-1 F3 && refused worker-1 146 --next soon && refused worker-1 146 --next "$pull/7"'
check_criterion "also a story of another project, or a pull request on GitHub" \
    'refused worker-1 http://gitea.test/other/plan/issues/1 && refused worker-1 https://github.com/club/app/pull/3'
# refused with a message that has <words>: <words> <arguments of session set...>
refused_saying() {
    local words="$1"
    shift
    refused "$@" && grep -qF -- "$words" "$WORK/notes"
}
elsewhere=http://elsewhere.example/club
check_criterion "an address on another host is refused, and the message says which Gitea" \
    'refused_saying "not on this repo'\''s Gitea, http://gitea.test" worker-1 "$elsewhere/plan/issues/1" &&
     refused_saying "not on this repo'\''s Gitea" worker-1 "$elsewhere/app/pulls/7" &&
     refused_saying "not on this repo'\''s Gitea" worker-1 146 --next "$elsewhere/plan/issues/1"'
check_criterion "also a host that only begins like it" \
    'refused worker-1 http://gitea.test.example/club/plan/issues/1 && refused worker-1 http://gitea.test.example/club/app/pulls/7'
check_criterion "a story or pull request that does not exist is refused, and that is said" \
    'refused_saying "$plan/issues/999 does not exist" worker-1 999 &&
     refused_saying "$plan/issues/999 does not exist" worker-1 146 --next 999 &&
     refused_saying "$pull/999 does not exist" worker-1 "$pull/999"'
check_criterion "set needs a name and what the session works on" 'refused worker-1 && refused worker-1 146 --next'
echo "not json" > "$record"
check_criterion "a damaged record is reported, and not written over" \
    '! work session set worker-1 146 && grep -q "sessions.json" "$WORK/notes" && [ "$(cat "$record")" = "not json" ]'
rm "$record"

# --- list ---
check_criterion "without a record, list says so" '[ "$(work session list)" = "No session has work recorded." ]'

# issue <number> <state>
issue() { echo "{\"number\": $1, \"state\": \"$2\"}" > "$gitea/issue-$1.json"; }
# column <id> <story>...: the stories in a column of the board
column() {
    local id="$1"
    shift
    printf '%s\n' "$@" | jq -s '[map({number: ., repository: {full_name: "club/plan"}})]' > "$gitea/column-$id.json"
}
# pull <number> <open|closed> <merged> <story> [draft]
pull_of() {
    jq -n --arg url "$pull/$1" --arg state "$2" --argjson merged "$3" --arg body "For club/plan#$4" \
        --argjson draft "${5:-false}" \
        '{html_url: $url, state: $state, merged: $merged, draft: $draft, title: "t", user: {login: "agent"},
          head: {sha: "head\($url | split("/") | last)"}, base: {repo: {full_name: "club/app"}}, body: $body}' > "$gitea/pull-$1.json"
    jq '[[{type: "pull_ref", ref_issue: {html_url, state, body, pull_request: {merged, draft}}}]]' "$gitea/pull-$1.json" > "$gitea/timeline-$4.json"
}
checked() { # <pull request> <main it was tested with>
    echo "[[{\"id\": 1, \"context\": \"just lint and test\", \"status\": \"success\", \"description\": \"passed with main $2\"}]]" \
        > "$gitea/statuses-head$1.json"
}
for n in 1 2 3 4 5 6; do issue "$n" open; done
issue 7 closed
column 1 6
column 2 1 2 3 5
column 3 4
column 4
pull_of 20 open false 2
pull_of 30 open false 3
checked 30 main1
pull_of 50 closed true 5
for n in 1 2 3 4 5 6 7; do work session set "s$n" "$n"; done
work session set s1 1 --next 6 --next 2
running s1 s2 s3 s4 s5 s6 s7
table="$(work session list)"
row() { grep "^| $1 |" <<< "$table"; }
state() { row "$1" | awk -F' \\| ' '{print $4}'; }

check_criterion "list is one table: Session, PRD, Now, State, Next" \
    '[ "$(head -n 1 <<< "$table")" = "| Session | PRD | Now | State | Next |" ] && ! grep -qv "^|" <<< "$table" && [ "$(wc -l <<< "$table")" -eq 9 ]'
check_criterion "Now and Next link to the stories" \
    '[ "$(row s1)" = "| s1 |  | [#1]($plan/issues/1) | in progress | [#6]($plan/issues/6), [#2]($plan/issues/2) |" ]'
check_criterion "a story with an open pull request is PR open" '[ "$(state s2)" = "PR open" ]'
check_criterion "and check passed when its check passed" '[ "$(state s3)" = "check passed" ]'
check_criterion "a story in To test is to test" '[ "$(state s4)" = "to test" ]'
check_criterion "also one whose pull request is merged and that nobody moved" '[ "$(state s5)" = "to test" ]'
check_criterion "one in Todo is not started, and a closed one done" \
    '[ "$(state s6)" = "not started" ] && [ "$(state s7)" = "done" ]'
# in_feature <story> <feature>: the story belongs to it
in_feature() {
    jq -n --argjson n "$1" --argjson f "$2" --arg url "$plan/issues/$1" \
        '{number: $n, state: "open", html_url: $url, milestone: {id: $f}}' > "$gitea/issue-$1.json"
}
prd() { row "$1" | awk -F' *\\| *' '{print $3}'; }
in_feature 1 9
table="$(work session list)"
check_criterion "PRD is the story's feature, as its short id with a link, and empty without one" \
    '[ "$(prd s1)" = "[F9]($plan/milestone/9)" ] && [ "$(prd s2)" = "" ]'
issue 1 open

checked 30 main0
table="$(work session list)"
check_criterion "a check from before the last merge is still passed" '[ "$(state s3)" = "check passed" ]'
checked 30 main1

# a draft is not in review: its story is still being worked on
pull_of 20 open false 2 true
pull_of 30 open false 3 true
table="$(work session list)"
check_criterion "a story with only a draft pull request is in progress, also when its check passed" \
    '[ "$(state s2)" = "in progress" ] && [ "$(state s3)" = "in progress" ]'
# a draft first and one that is ready after it, both for story 3
cp "$gitea/timeline-3.json" "$WORK/first.json"
pull_of 31 open false 3
checked 31 main1
sed -i 's/"success"/"failure"/' "$gitea/statuses-head30.json" # so that the draft's own state would show
jq -s '[[.[][][]]]' "$WORK/first.json" "$gitea/timeline-3.json" > "$WORK/both.json"
cp "$WORK/both.json" "$gitea/timeline-3.json"
table="$(work session list)"
check_criterion "with one that is ready too, it has the state of that one" '[ "$(state s3)" = "check passed" ]'
checked 30 main1
pull_of 20 open false 2
pull_of 30 open false 3

rm "$record"
pull_of 60 closed false 1
work session set a "$pull/20"
work session set b "$pull/30"
work session set c "$pull/50"
work session set d "$pull/60"
running a b c d
table="$(work session list)"
check_criterion "a pull request is shown with its repo, as open or with its check passed" \
    '[ "$(row a)" = "| a |  | [app#20]($pull/20) | PR open |  |" ] && [ "$(state b)" = "check passed" ]'
check_criterion "a merged one is to test while its story is open, and a closed one says so" \
    '[ "$(state c)" = "to test" ] && [ "$(state d)" = "closed" ]'

in_feature 2 9
in_feature 3 4
table="$(work session list)"
check_criterion "PRD of a pull request is the feature of the story on its For line" \
    '[ "$(prd a)" = "[F9]($plan/milestone/9)" ] && [ "$(prd b)" = "[F4]($plan/milestone/4)" ] && [ "$(prd d)" = "" ]'

running a c d
table="$(work session list)"
check_criterion "a session that is gone still shows its PRD" '[ "$(prd b)" = "[F4]($plan/milestone/4)" ]'
table="$(work session list)"
check_criterion "a session no longer seen as running is shown as gone" '[ "$(state b)" = "gone" ] && [ "$(state a)" = "PR open" ]'
rm "$WORK/running.json"
table="$(work session list)"
check_criterion "when the running sessions cannot be read, none is called gone, and that is said" \
    '[ "$(state b)" = "check passed" ] && grep -q "which sessions run" "$WORK/notes"'
running a b c d
rm "$gitea/pull-20.json"
table="$(work session list)"
check_criterion "what cannot be read is unknown, and the rest is shown" \
    '[ "$(state a)" = "unknown" ] && [ "$(state b)" = "check passed" ]'
# what comes before the first empty line, and after it
above() { sed '/^$/,$d' <<< "$table"; }
below() { sed '1,/^$/d' <<< "$table"; }
check_criterion "the reason is after the table, with the name of the session, and not inside it" \
    '[ "$(above | grep -c "^|")" -eq 6 ] && [ "$(above | wc -l)" -eq 6 ] &&
     [ "$(below)" = "- a: gt: 404 repos/club/app/pulls/20" ] && ! grep -q 404 "$WORK/notes"'
echo '{"x|y": {"now": "http://gitea.test/club/plan/issues/1", "next": []}}' > "$record"
running "x|y"
check_criterion "a pipe in a name does not break the table" 'work session list | grep -qF "| x\\|y |"'
rm "$record"

# --- several pieces of work in one session ---
in_feature 1 9
check_criterion "set takes several stories and pull requests" \
    'work session set w 1 "$pull/30" --next 6 && [ "$(work session list | wc -l)" -eq 4 ]'
running w
table="$(work session list)"
check_criterion "each has a row with its PRD and state, and Next stands on the first only" \
    '[ "$(sed 1,2d <<< "$table")" = "| w | [F9]($plan/milestone/9) | [#1]($plan/issues/1) | in progress | [#6]($plan/issues/6) |
| w | [F4]($plan/milestone/4) | [app#30]($pull/30) | check passed |  |" ]'
before="$(cat "$record")"
check_criterion "one that is refused leaves the whole record as before" \
    'refused w 1 999 && refused w 1 F3 && refused w 1 --soon'
rm "$record"

work session set w 1 "$pull/30"
running other
table="$(work session list)"
check_criterion "a session that is gone still shows the PRD of each piece, so none looks unstaffed" \
    '[ "$(prd w | paste -sd " ")" = "[F9]($plan/milestone/9) [F4]($plan/milestone/4)" ]'
running w
# as written before a session could hold more than one
echo "{\"w\": {\"now\": \"$plan/issues/1\", \"next\": [\"$plan/issues/6\"]}}" > "$record"
table="$(work session list)"
check_criterion "a record with one Now reads as before" \
    '[ "$(sed 1,2d <<< "$table")" = "| w | [F9]($plan/milestone/9) | [#1]($plan/issues/1) | in progress | [#6]($plan/issues/6) |" ]'
rm "$record"

# --- GitHub ---
cat > "$WORK/bin/gh" << 'FAKE'
#!/bin/bash
while [[ $# -gt 0 ]]; do
    case "$1" in
        --jq) filter="$2"; shift ;;
        issue | pr) what="$1 $2"; number="$3"; shift ;;
    esac
    shift
done
case "$what" in
    "pr list") cat "$WORK/prs.json" ;;
    "issue view" | "pr view") jq -r "${filter:-.}" "$WORK/view-${number##*/}.json" ;;
esac
FAKE
chmod +x "$WORK/bin/gh"
echo '{"service": "github"}' > "$WORK/repo/.skali.json"
git -C "$WORK/repo" remote set-url origin git@github.com:club/app.git
hub=https://github.com/club/app
echo '{"state": "OPEN"}' > "$WORK/view-11.json"
echo '{"state": "OPEN"}' > "$WORK/view-12.json"
echo '{"state": "CLOSED"}' > "$WORK/view-13.json"
# prs <draft of #30> [ready one as well]: the open pull requests of story 12
prs() {
    jq -n --arg hub "$hub" --argjson draft "$1" --argjson more "${2:-false}" \
        '[{url: "\($hub)/pull/30", body: "Closes #12", isDraft: $draft}] +
         (if $more then [{url: "\($hub)/pull/31", body: "Closes #12", isDraft: false}] else [] end)' > "$WORK/prs.json"
}
prs false
jq -n --arg url "$hub/pull/30" '{url: $url, title: "t", body: "Closes #12", author: {login: "bot"}, state: "OPEN", isDraft: true,
    headRefOid: "abc", mergeable: "MERGEABLE", statusCheckRollup: [{status: "COMPLETED", conclusion: "SUCCESS"}]}' > "$WORK/view-30.json"
for n in 11 12 13; do work session set "h$n" "$n"; done
work session set h30 "$hub/pull/30"
running h11 h12 h13 h30
table="$(work session list)"
check_criterion "on GitHub the states come from its issues and pull requests" \
    '[ "$(state h11)" = "in progress" ] && [ "$(state h12)" = "check passed" ] && [ "$(state h13)" = "done" ] && [ "$(state h30)" = "check passed" ]'
prs true
table="$(work session list)"
check_criterion "on GitHub too, a story with only a draft is in progress, and the draft itself has its own state" \
    '[ "$(state h12)" = "in progress" ] && [ "$(state h30)" = "check passed" ]'
jq '.url |= sub("30$"; "31") | .isDraft = false | .statusCheckRollup = []' "$WORK/view-30.json" > "$WORK/view-31.json"
prs true true
table="$(work session list)"
check_criterion "with one that is ready too, it has the state of that one" '[ "$(state h12)" = "PR open" ]'
prs false

jq -n '{state: "OPEN", body: "## Parent\r\n\r\n#9\r\n\r\n## What to build\r\n\r\nSee #7."}' > "$WORK/view-12.json"
table="$(work session list)"
prd9="[app#9]($hub/issues/9)"
check_criterion "on GitHub PRD is the parent of the story, also of the one a pull request closes" \
    '[ "$(prd h12)" = "$prd9" ] && [ "$(prd h30)" = "$prd9" ] && [ "$(prd h11)" = "" ]'

before="$(cat "$record")"
check_criterion "on GitHub an address on another host is refused" \
    'refused_saying "not on this repo'\''s GitHub" h11 http://elsewhere.example/club/app/issues/11 &&
     refused_saying "not a pull request on GitHub" h11 http://elsewhere.example/club/app/pull/30'

check_criterion "on GitHub too, a story or pull request that does not exist is refused" \
    'refused_saying "$hub/issues/999 does not exist" h11 999 && refused_saying "$hub/pull/999 does not exist" h11 "$hub/pull/999"'

# --- the command ---
# the text of a file on one line, so that a phrase may wrap
says() { tr -s '\n ' ' ' < "$1" | grep -qF -- "$2"; }
skill=skills/list-sessions/SKILL.md
command=commands/list-sessions.md

check_criterion "the command includes the skill" "grep -qF '$skill' $command"
check_criterion "the skill runs the list" "grep -qxF 'skali-work session list' $skill"
check_criterion "and shows the table without adding details" \
    "says $skill 'Print the table exactly as received' && says $skill 'Add no details'"
for f in $skill $command; do
    check_criterion "$f runs on haiku with low effort, and may run only the list" \
        "grep -qx 'model: haiku' $f && grep -qx 'effort: low' $f && grep -qx 'allowed-tools: Bash(skali-work session list)' $f"
done
check_criterion "the skill says what the PRD column is" \
    "says $skill 'the PRD of that work' && says $skill 'empty when there is none'"
check_criterion "and the README names the columns" "says README.md 'Session, PRD, Now, State and Next'"
check_criterion "it says how several pieces of work show" \
    "says $skill 'one row for each piece of work' && says $skill 'what comes next stands on the first row of the session only' &&
     says README.md 'one row for each piece of work'"
check_criterion "and the reasons below it" "says $skill 'the lines below the table'"
check_criterion "Claude may invoke the command itself" "[ -f $command ] && ! grep -q 'disable-model-invocation' $command"

# --- orchestrate ---
orchestrate=skills/orchestrate/SKILL.md
for f in $orchestrate commands/orchestrate.md; do
    check_criterion "$f may keep the record" \
        "grep '^allowed-tools:' $f | grep -qF 'Bash(skali-work session set *), Bash(skali-work session free *), Bash(skali-work session list)'"
done
check_criterion "the orchestrator records the work it gives out" \
    "says $orchestrate 'Record what you gave out: \`skali-work session set <session> <story or PR>... --next <story>...\`'"
check_criterion "and when it changes or is finished" \
    "says $orchestrate 'update the record first' && says $orchestrate '\`skali-work session free <session>\`'"
check_criterion "and reads it after a restart" "says $orchestrate 'After a restart, read \`skali-work session list\` first'"

# --- the README ---
check_criterion "the README lists the command" "grep -qF '| \`/skali:list-sessions\` |' README.md"
check_criterion "and describes the record" \
    "says README.md '\`skali-work session set\`' && says README.md '\`skali-work session free\`' && says README.md '~/.local/share/skali/sessions.json'"

states='not started, in progress, PR open, check passed, to test, done, merged, closed, gone or unknown'
for f in README.md $skill; do
    check_criterion "$f names every state" "says $f '$states'"
done
for f in README.md $skill $orchestrate; do
    check_criterion "$f says where the record is with XDG_DATA_HOME" \
        "says $f '\`\$XDG_DATA_HOME/skali/sessions.json\`' && says $f '~/.local/share/skali/sessions.json'"
done

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All session tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
