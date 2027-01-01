#!/usr/bin/env bash
# One round on a real Gitea: a feature, its stories, a pull request, its merge.
# Starts a Gitea of its own with skali-factory's scripts and removes it.
#   SKALI_FACTORY_DIR   where skali-factory is, ../skali-factory by default
#
# `just test-gitea` runs it. It is not part of `just test`, since CI has no
# skali-factory.
set -euo pipefail
plugin="$(cd "$(dirname "$0")/.." && pwd)"
cd "${SKALI_FACTORY_DIR:-$plugin/../skali-factory}"
source scripts/test-lib.sh
own_gitea plugin "${FACTORY_PLUGIN_PORT:-16000}"
# the test ends in another folder than it cleans up from
factory=$PWD
trap 'cd "$factory"; remove_gitea; rm -rf "$XDG_CONFIG_HOME"' EXIT
unset GITEA_CLI_CONFIG_DIR GITEA_CLI_HOST

start
scripts/gitea.sh admin owner > /dev/null 2>&1
scripts/project.sh project club > /dev/null
scripts/project.sh repo club app > /dev/null

export GITEA_CLI_CONFIG_DIR=$XDG_CONFIG_HOME/skali-factory/gt
# the agents' settings, apart from those that `just admin` made for the owner
export GIT_CONFIG_GLOBAL=$XDG_CONFIG_HOME/agent-gitconfig
git config --global user.name test
git config --global user.email test@factory.local
git config --global "credential.$base.helper" '!gt auth git-credential'
git clone --quiet "$base/club/app.git" "$XDG_CONFIG_HOME/app"
cd "$XDG_CONFIG_HOME/app"
echo '{"service": "gitea"}' > .skali.json
echo .skali.json >> .git/info/exclude

work() {
    "$plugin/bin/skali-work" "$@"
}
# the record of the sessions in the test's own folder, never the developer's,
# and a stand-in that says which sessions run
export XDG_DATA_HOME=$XDG_CONFIG_HOME/data
mkdir "$XDG_CONFIG_HOME/bin"
printf '#!/bin/sh\necho %s\n' "'[{\"name\": \"worker\"}]'" > "$XDG_CONFIG_HOME/bin/claude"
chmod +x "$XDG_CONFIG_HOME/bin/claude"
PATH=$XDG_CONFIG_HOME/bin:$PATH
state() { # the State column of the session "worker"
    work session list | awk -F' [|] ' '/^[|] worker /{print $4}'
}
stories() { # <jq filter>
    work feature stories "$feature" | jq -c "$1"
}
result() { # <command...>; "done" or "refused"
    "$@" > /dev/null 2>&1 && echo "done" || echo refused
}
place() { # <story>: its column
    local column
    for column in $(agent_api GET /orgs/club/projects/1/columns | jq -r '.[].id'); do
        agent_api GET "/orgs/club/projects/1/columns/$column/issues" |
            jq -e --argjson n "$1" 'any(.number == $n)' > /dev/null || continue
        agent_api GET "/orgs/club/projects/1/columns/$column" | jq -r .title
    done
}

expect "it finds the plan" "gitea club/app, features and stories in club/plan" "$(work where)"

text=$XDG_CONFIG_HOME/text.md
printf '## Problem Statement\n\nA "quoted" text, with $HOME and `code`.\n' > "$text"
feature=$(work feature create --title "PRD: Borrow a book" --body-file "$text")
expect "a feature has an address in the plan" "$base/club/plan/milestone/1" "$feature"
expect "it is a feature, by its address and by F1" "feature	Borrow a book|feature	Borrow a book" \
    "$(work kind "$feature")|$(work kind F1)"
expect "its text is kept" "$(cat "$text")" "$(work feature view F1 | sed '1,/^--$/d')"
expect "in a file of the plan" "$(cat "$text")" \
    "$(agent_api GET /repos/club/plan/contents/features/F1.md | jq -r '.content | @base64d')"
expect "that the feature links to" "The PRD: [features/F1.md]($base/club/plan/src/branch/main/features/F1.md)" \
    "$(agent_api GET /repos/club/plan/milestones/1 | jq -r .description)"
sha=$(agent_api GET /repos/club/plan/contents/features/F1.md | jq -r .sha)
agent_api PUT /repos/club/plan/contents/features/F1.md \
    "$(jq -n --arg sha "$sha" '{sha: $sha, message: "docs(plan): change F1", branch: "main", content: ("Changed\n" | @base64)}')" > /dev/null
expect "a change of the file is what is read, and it has a history" "Changed 2" \
    "$(work feature view F1 | tail -n 1) $(agent_api GET '/repos/club/plan/commits?path=features/F1.md' | jq length)"

printf '## What to build\n\nOne.\n\n## Acceptance criteria\n\n- [ ] It works\n' > "$text"
one=$(work story create --feature "$feature" --title "Search" --body-file "$text")
two=$(work story create --feature F1 --title "Reserve" --body-file "$text" --blocked-by 1)
printf '\nType: HITL\n' >> "$text"
three=$(work story create --feature F1 --title "Judge the look" --type test --body-file "$text" --blocked-by "$one" --blocked-by "$two")
expect "a story has an address in the plan" "$base/club/plan/issues/1" "$one"
expect "a new story is in Todo" Todo "$(place 1)"
expect "it says which repo it changes: the one it was made in" "app app" \
    "$(work story view 1 | sed -n 's/^repo:\t//p') $(stories '.[0].repo' | tr -d '"')"
expect "it is a story, a bug or a test" "story story [\"story\",\"story\",\"test\"]" \
    "$(work story view 1 | sed -n 's/^type:\t//p') $(work story view 2 | sed -n 's/^type:\t//p') $(stories 'map(.type)')"
expect "and nothing else" refused "$(result work story create --feature F1 --title x --type idea --body-file "$text")"
expect "the stories know what comes first" '[[1,"open",[],false],[2,"open",[1],false],[3,"open",[1,2],true]]' \
    "$(stories 'map([.number, .status, .waits_for, .by_hand])')"
expect "a story shows its feature and what blocks it" "F1 Borrow a book|#1 Search (open)" \
    "$(work story view "$two" | sed -n 's/^feature:\t//p')|$(work story view 2 | sed -n 's/^blocked by:\t//p')"
expect "a story of another project is refused" refused "$(result work story view "$base/other/plan/issues/1")"

work story start "$one"
expect "a started story is in progress" "In progress working" "$(place 1) $(stories '.[0].status' | tr -d '"')"
expect "nobody else can start it" refused "$(result work story start 1)"

git checkout --quiet -b feat/search
echo search > search.md
git add search.md
git commit --quiet -m "feat: search"
git push --quiet -u origin feat/search 2> /dev/null
printf '## Summary\n\nAdds the search, with `code` and $HOME.\n\n## Not verified\n\n- nothing\n' > "$text"
pr=$(work pr create --title "feat: search" --body-file "$text" --story "$one" 2> "$XDG_CONFIG_HOME/notes")
expect "the pull request is in the code repo" "$base/club/app/pulls/1" "$pr"
expect "the owner is asked for a review" "owner" \
    "$(agent_api GET /repos/club/app/pulls/1 | jq -r '.requested_reviewers | map(.login) | join(",")')$(cat "$XDG_CONFIG_HOME/notes")"
expect "its body arrives whole, with the line that names its story" \
    "$(cat "$text")"$'\n\n\n'"For club/plan#1" "$(work pr view "$pr" | jq -r .body)"
: > "$XDG_CONFIG_HOME/empty"
expect "an empty body is refused" "the body file is empty" \
    "$(work pr create --title "feat: search" --body-file "$XDG_CONFIG_HOME/empty" --story "$one" 2>&1 | grep -o 'the body file is empty')"
printf 'New, with `code`.\n' > "$XDG_CONFIG_HOME/new"
expect "its title and body are replaced, and the line that names its story stays" \
    "feat: search books|$(cat "$XDG_CONFIG_HOME/new")"$'\n\n\n'"For club/plan#1" \
    "$(work pr edit "$pr" --title "feat: search books" --body-file "$XDG_CONFIG_HOME/new" > /dev/null
        work pr view "$pr" | jq -r '"\(.title)|\(.body)"')"
printf '\x89PNG\r\n\x1a\n' > "$XDG_CONFIG_HOME/shot.png"
echo notes > "$XDG_CONFIG_HOME/notes.txt"
work pr comment "$pr" --attach "$XDG_CONFIG_HOME/shot.png" "$XDG_CONFIG_HOME/notes.txt" > /dev/null
expect "a comment has the files attached" '["Attached: shot.png, notes.txt",["notes.txt","shot.png"]]' \
    "$(agent_api GET /repos/club/app/issues/1/comments | jq -c '.[-1] | [.body, ([.assets[].name] | sort)]')"
echo "The menu at 360 px." > "$XDG_CONFIG_HOME/note.md"
work pr comment "$pr" --body-file "$XDG_CONFIG_HOME/note.md" --attach "$XDG_CONFIG_HOME/shot.png" > /dev/null
expect "and its text, when it has one" '["The menu at 360 px.",["shot.png"]]' \
    "$(agent_api GET /repos/club/app/issues/1/comments | jq -c '.[-1] | [.body, ([.assets[].name] | sort)]')"
work story comment "$one" --body-file "$XDG_CONFIG_HOME/note.md" --attach "$XDG_CONFIG_HOME/shot.png" > /dev/null
expect "a story takes a comment with a file too" '["The menu at 360 px.",["shot.png"]]' \
    "$(agent_api GET /repos/club/plan/issues/1/comments | jq -c '.[-1] | [.body, ([.assets[].name] | sort)]')"
# more than Linux takes as one argument (128 KiB)
{ head -c 200000 /dev/zero | tr '\0' x; echo; } > "$XDG_CONFIG_HOME/long"
work pr comment "$pr" --body-file "$XDG_CONFIG_HOME/long" --attach "$XDG_CONFIG_HOME/shot.png" > /dev/null
expect "a pull request takes a comment over 128 KiB" '[200000,["shot.png"]]' \
    "$(agent_api GET /repos/club/app/issues/1/comments | jq -c '.[-1] | [(.body | length), [.assets[].name]]')"
work story comment "$one" --body-file "$XDG_CONFIG_HOME/long" > /dev/null
expect "and a story" 200000 \
    "$(agent_api GET /repos/club/plan/issues/1/comments | jq '.[-1].body | length')"
expect "not on a pull request elsewhere" "refused refused" \
    "$(result work pr edit http://elsewhere.example/club/app/pulls/1 --title "feat: x" --body-file "$text") $(result work pr comment http://elsewhere.example/club/app/pulls/1 --attach "$text")"
expect "the story has its pull request" "[\"review\",\"$pr\"]" "$(stories '.[0] | [.status, .pr]')"
expect "the session record refuses an address on another host" refused \
    "$(result work session set worker http://elsewhere.example/club/plan/issues/1)"
expect "and a story and a pull request that do not exist" "refused refused" \
    "$(result work session set worker 999) $(result work session set worker "$base/club/app/pulls/999")"
work session set worker 1 --next "$two"
expect "the session list links to the feature and the story, with its state and what comes next" \
    "| worker | [F1]($feature) | [#1]($one) | PR open | [#2]($two) |" "$(work session list | tail -n 1)"
work session set worker "$pr"
expect "for a pull request the feature is that of the story it is for" \
    "| worker | [F1]($feature) | [app#1]($pr) | PR open |  |" "$(work session list | tail -n 1)"
work session set worker "$pr" "$two"
expect "a session with two pieces of work has a row for each, with its PRD and state" \
    "| worker | [F1]($feature) | [app#1]($pr) | PR open |  |
| worker | [F1]($feature) | [#2]($two) | not started |  |" "$(work session list | tail -n 2)"
work story move 1 todo
expect "the list counts a story in review as being worked on" "| 3 | 0 | 0 | 1 | 2 |" \
    "$(work feature list | grep -o '| 3 | .*')"

# --- a draft is not in review ---
work session set worker 1
work pr draft "$pr"
expect "a story with only a draft pull request is working, and keeps it" "[\"working\",\"$pr\"]" \
    "$(stories '.[0] | [.status, .pr]')"
expect "the list counts it as being worked on, also from Todo" "| 3 | 0 | 0 | 1 | 2 |" \
    "$(work feature list | grep -o '| 3 | .*')"
expect "and the session list says that it is in progress" "in progress" "$(state)"
git checkout --quiet -b feat/search-more
git commit --quiet --allow-empty -m "feat: search more"
git push --quiet -u origin feat/search-more 2> /dev/null
more=$(work pr create --title "feat: search more" --body-file "$text" --story "$one" 2> /dev/null)
expect "with a pull request that is ready too it is in review" "review PR open" \
    "$(stories '.[0].status' | tr -d '"') $(state)"
expect "and it names that one, not the draft before it" "$more" "$(stories '.[0].pr' | tr -d '"')"
agent_api PATCH "/repos/club/app/pulls/${more##*/}" '{"state":"closed"}' > /dev/null
expect "a closed one does not count" working "$(stories '.[0].status' | tr -d '"')"
# "pr ready" wants a check; on Gitea the title alone makes a draft
agent_api PATCH "/repos/club/app/pulls/${pr##*/}" '{"title":"feat: search books"}' > /dev/null
expect "it is in review again when its pull request is ready again" "review PR open" \
    "$(stories '.[0].status' | tr -d '"') $(state)"
work story move 1 in-progress
expect "it is open" OPEN "$(work pr state "$pr")"
expect "a story does not move before the merge" refused "$(result work pr merged "$pr")"

for _ in $(seq 20); do
    [[ "$(agent_api GET /repos/club/app/pulls/1 | jq .mergeable)" == true ]] && break
    sleep 0.5
done
agent_api POST /repos/club/app/pulls/1/merge '{"Do":"squash"}' > /dev/null
expect "the wait for the merge ends" "merged: $pr"$'\n'"Story 1 is ready to be tested: $one" \
    "$(WAIT_FOR_MERGE_SECONDS=1 timeout 20 "$plugin/bin/skali-wait-for-merge" "$pr" 2>&1)"
expect "the story is then to be tested, and still open" "To test open" \
    "$(place 1) $(agent_api GET /repos/club/plan/issues/1 | jq -r .state)"
expect "the next story no longer waits" '[["to-test",[]],["open",[]],["open",[2]]]' \
    "$(stories 'map([.status, .waits_for])')"

work story move 1 done
expect "a story can be moved" Done "$(place 1)"

git checkout --quiet -b feat/draft
git commit --quiet --allow-empty -m "feat: draft"
git push --quiet -u origin feat/draft 2> /dev/null
draft=$(work pr create --title "feat: draft" --body-file "$text" --draft)
expect "a draft has no reviewer" "true 0" \
    "$(agent_api GET "/repos/club/app/pulls/${draft##*/}" | jq -r '"\(.draft) \(.requested_reviewers // [] | length)"')"

work pr edit "$draft" --title "feat: drafted" --body-file "$text" > /dev/null
expect "a draft that is edited stays a draft" "true WIP: feat: drafted" \
    "$(agent_api GET "/repos/club/app/pulls/${draft##*/}" | jq -r '"\(.draft) \(.title)"')"
work pr edit "$draft" --title "feat: draft" --body-file "$text" > /dev/null

# --- a draft becomes ready ---
view() { # <pull request> <jq filter>
    work pr view "$1" | jq -r "$2"
}
branch() { # <name> <justfile>: a new branch from main, pushed
    git fetch --quiet origin
    git checkout --quiet -b "$1" origin/main
    printf '%s\n' "$2" > justfile
    git add justfile
    git commit --quiet -m "feat: $1"
    git push --quiet -u origin "$1" 2> /dev/null
}
push() {
    git add --all
    git commit --quiet -m "test: change"
    git push --quiet origin feat/draft 2> /dev/null
}
recipes=$'lint:\n    @true\ntest:\n    @echo "the tests ran" && test ! -e fault && test -e search.md'
expect "the pull requests of the project are listed" "$draft	draft	WIP: feat: draft" "$(work pr list)"
expect "a draft without a check" "true not-run no" "$(view "$draft" '"\(.draft) \(.checks) \(.conflicts)"')"
expect "it cannot be marked ready" "refused true" "$(result work pr ready "$draft") $(view "$draft" .draft)"

echo "$recipes" > justfile
touch fault
push
expect "a check that fails says what failed" "the tests ran" \
    "$(work pr check "$draft" 2>&1 | grep -x 'the tests ran')"
expect "it is seen on the commit" "failed refused" "$(view "$draft" .checks) $(result work pr ready "$draft")"
git rm --quiet fault
push
expect "a new commit has no check" not-run "$(view "$draft" .checks)"
expect "the check passes, together with what was merged before" "done" "$(result work pr check "$draft")"
expect "it is seen, and there is no conflict" "passed no" "$(view "$draft" '"\(.checks) \(.conflicts)"')"
work session set worker "$draft"
expect "a session with a pull request sees that its check passed" "check passed" "$(state)"
expect "the check leaves no worktree" 1 "$(git worktree list | wc -l)"
expect "the change can be read" "+++ b/justfile" "$(work pr diff "$draft" | grep -F '+++ b/justfile')"
expect "another repo's pull request cannot be checked here" refused \
    "$(result work pr check "$base/club/plan/pulls/1")"

work pr ready "$draft"
expect "with a good check it becomes ready, and the owner is asked" "false owner" \
    "$(agent_api GET "/repos/club/app/pulls/${draft##*/}" |
        jq -r '"\(.draft) \(.requested_reviewers | map(.login) | join(","))"')"
work pr draft "$draft"
expect "it can be made a draft again" true "$(view "$draft" .draft)"
work pr ready "$draft"

branch feat/late "$recipes"
late=$(work pr create --title "feat: late" --body-file "$text" --draft)
work pr check "$late" > /dev/null
branch feat/other "test: other"
other=$(work pr create --title "feat: other" --body-file "$text" --draft)
for _ in $(seq 20); do
    [[ "$(agent_api GET "/repos/club/app/pulls/${draft##*/}" | jq .mergeable)" == true ]] && break
    sleep 0.5
done
agent_api POST "/repos/club/app/pulls/${draft##*/}/merge" '{"Do":"squash"}' > /dev/null
expect "it is merged" MERGED "$(work pr state "$draft")"
expect "a check from before the last merge is passed, and accepted without a conflict" "passed no done" \
    "$(view "$late" '"\(.checks) \(.conflicts)"') $(result work pr ready "$late")"
expect "the check finds a conflict with main" "refused failed yes" \
    "$(result work pr check "$other") $(view "$other" '"\(.checks) \(.conflicts)"')"

# --- questions to the developer ---
expect "without a question the list says so" "No open questions." "$(work question list)"
printf 'Context: built, see %s\nOptions: a / b. Recommended: a\nQuestion: a or b?\n' "$other" > "$XDG_CONFIG_HOME/question"
expect "a question is added to a draft, and to a story" "app#${other##*/}-Q1 plan#1-Q1" \
    "$(work question add "$other" --title "which one" --body-file "$XDG_CONFIG_HOME/question") $(work question add "$base/club/plan/issues/1" --title "for the story" --body-file "$XDG_CONFIG_HOME/question")"
expect "both are listed, with what they are about" \
    "app#${other##*/} Q1: which one|About: pull request \"feat: other\", $other|plan#1 Q1: for the story|About: story \"Search\", $base/club/plan/issues/1" \
    "$(work question list | grep -E '^(app#|plan#|About:)' | paste -sd '|')"
expect "one is shown in full" "Options: a / b. Recommended: a" "$(work question view "app#${other##*/}-Q1" | grep '^Options:')"
work pr edit "$other" --title "feat: other" --body-file "$text" > /dev/null
expect "a new description keeps the question" listed "$(work question list | grep -q "^app#" && echo listed)"
echo "Take b." > "$XDG_CONFIG_HOME/answer"
work question answer "$other" Q1 --body-file "$XDG_CONFIG_HOME/answer"
expect "an answered one is no longer listed, and a draft stays a draft" "plan#1 true" \
    "$(work question list | grep -oE '^[a-z]+#[0-9]+' | paste -sd ' ') $(view "$other" .draft)"
expect "it keeps its answer and the question" "app#${other##*/} Q1 (answered): which one|Answer: Take b." \
    "$(work question view "app#${other##*/}-Q1" | grep -E '^(app#|Answer:)' | paste -sd '|')"
work question answer "$base/club/plan/issues/1" Q1 --body-file "$XDG_CONFIG_HOME/answer"
expect "a story takes an answer too" "No open questions." "$(work question list)"
expect "an answer is not written on another host" refused \
    "$(result work question answer http://elsewhere.example/club/plan/issues/1 Q1 --body-file "$XDG_CONFIG_HOME/answer")"

# --- a story's text is changed ---
kept() { # what an edit must not change
    echo "$(agent_api GET /repos/club/plan/issues/1 | jq -c '[.title, .milestone.id, [.labels[].name], .state]') $(place 1)"
}
before=$(kept)
work story text 1 > "$XDG_CONFIG_HOME/base"
sed 's/^One\.$/Two./' "$XDG_CONFIG_HOME/base" > "$XDG_CONFIG_HOME/new"
work story edit 1 --body-file "$XDG_CONFIG_HOME/new" --base-file "$XDG_CONFIG_HOME/base"
expect "a story's text is replaced, and view shows it" "Two." "$(work story view 1 | grep -x 'Two\.')"
expect "an edit of a text that changed since it was read is refused" "refused Two." \
    "$(result work story edit 1 --body-file "$XDG_CONFIG_HOME/base" --base-file "$XDG_CONFIG_HOME/base") $(work story text 1 | grep -x 'Two\.')"
work story edit 1 --old "Answer: Take b." --new "Answer: Take a."
expect "an answer is changed in the text" "Answer: Take a." "$(work question view plan#1-Q1 | grep '^Answer:')"
expect "and nothing else of the story" "$before" "$(kept)"

# --- a story for another repo ---
away=$(work story create --feature F1 --title "Elsewhere" --body-file "$text" --repo other)
expect "a story can be for another repo" '["other",false]' "$(stories '.[] | select(.title == "Elsewhere") | [.repo, .here]')"
expect "it cannot be started here" "refused Todo" "$(result work story start "$away") $(place "${away##*/}")"
expect "one label for each repo" "repo/app,repo/other" \
    "$(agent_api GET /repos/club/plan/labels | jq -r 'map(.name | select(startswith("repo/"))) | sort | join(",")')"
agent_api PATCH "/repos/club/plan/issues/${away##*/}" '{"state":"closed"}' > /dev/null

# --- the tester ---
manual=$(work story create --feature F1 --title "Try it on a phone" --type test --body-file "$text")
work story start "$manual"
expect "a manual test is taken, and passes without a pull request" "In progress done Done closed" \
    "$(place "${manual##*/}") $(result work story pass "$manual") $(place "${manual##*/}") $(work story view "$manual" | sed -n 's/^state:\t//p')"
expect "a story in progress that is no manual test cannot pass" refused "$(work story move 1 in-progress; result work story pass 1)"
work story move 1 to-test
work session set worker 1
expect "the session list says that it is to be tested" "to test" "$(state)"
echo "Steps: search for nothing. It stops." > "$text"
expect "a story that is not to be tested cannot pass" refused "$(result work story pass 2)"
expect "a fault needs its report" refused "$(result work story fail 1)"
work story fail 1 --body-file "$text"
expect "a story that failed is in Todo again, with the report" "Todo open Steps: search for nothing. It stops." \
    "$(place 1) $(stories '.[0].status' | tr -d '"') $(work story view 1 | tail -n 2)"
expect "it can be started again" "done" "$(result work story start 1)"
work story move 1 to-test
work story move 2 to-test
expect "a story does not pass before the one it builds on" refused "$(result work story pass 2)"
echo "Tested." > "$text"
work story pass 1 --body-file "$text"
expect "a story that passed is done and closed" "Done done" "$(place 1) $(stories '.[0].status' | tr -d '"')"
expect "and then the next one can pass" "done" "$(result work story pass 2)"
expect "the session's story is done" "done" "$(state)"

# as long as real ones: together more than fits in an argument
for n in 1 2 3; do
    { head -c 60000 /dev/zero | tr '\0' x; echo; } > "$XDG_CONFIG_HOME/long"
    work story create --feature F1 --title "Long $n" --body-file "$XDG_CONFIG_HOME/long" > /dev/null
done
expect "long stories can be listed" 3 "$(stories 'map(select(.title | startswith("Long"))) | length')"
work feature create --title "A | pipe" --body-file "$text" > /dev/null
# as it was before the texts were files
agent_api PATCH /repos/club/plan/milestones/2 '{"description":"In the milestone"}' > /dev/null
expect "a feature with its text in the milestone can be read" "In the milestone" "$(work feature view F2 | tail -n 1)"
list=$(work feature list)
expect "the list is one table" "| PRD | Title | Stories | Closed | To test | Being worked on | Left |" "$(head -n 1 <<< "$list")"
listed() { # <part of a row>
    grep -qF -- "$1" <<< "$list" && echo "listed"
}
expect "each with its address" listed "$(listed "| [F1]($feature) |")"
expect "with how many stories it has and where they are" listed "$(listed '| Borrow a book | 8 | 4 | 0 | 0 | 4 |')"
expect "a feature without stories" listed "$(listed '| A \| pipe | 0 | 0 | 0 | 0 | 0 |')"
expect "but not the stories themselves" "" "$(listed 'Judge the look')"

# Gitea gives each blocker as its whole issue: together more than fits in an
# argument, as does one story of the feature
heavy=$(work feature create --title "Heavy" --body-file "$text")
{ head -c 10000 /dev/zero | tr '\0' x; echo; } > "$XDG_CONFIG_HOME/long"
blockers=()
for n in $(seq 15); do
    blocker=$(work story create --feature "$heavy" --title "Blocker $n" --body-file "$XDG_CONFIG_HOME/long")
    blockers+=(--blocked-by "$blocker")
done
{ head -c 200000 /dev/zero | tr '\0' x; echo; } > "$XDG_CONFIG_HOME/long"
blocked=$(work story create --feature "$heavy" --title "Blocked" --body-file "$XDG_CONFIG_HOME/long" "${blockers[@]}")
expect "a story with long blockers can be viewed" "15" \
    "$(work story view "$blocked" | sed -n 's/^blocked by:\t//p' | grep -o 'Blocker [0-9]*' | wc -l)"
expect "and its long feature listed" "16 15" \
    "$(work feature stories "$heavy" | jq -r '"\(length) \(.[-1].waits_for | length)"')"

[[ $errors -eq 0 ]] || exit 1
echo "The round on Gitea passed."
