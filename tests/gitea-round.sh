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
export GIT_CONFIG_GLOBAL=$XDG_CONFIG_HOME/gitconfig
git config --global user.name test
git config --global user.email test@factory.local
git config --global "credential.$base.helper" '!gt auth git-credential'
git clone --quiet "$base/club/app.git" "$XDG_CONFIG_HOME/app"
cd "$XDG_CONFIG_HOME/app"
echo '{"service": "gitea"}' > .skali.json

work() {
    "$plugin/bin/skali-work" "$@"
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

printf '## What to build\n\nOne.\n\n## Acceptance criteria\n\n- [ ] It works\n' > "$text"
one=$(work story create --feature "$feature" --title "Search" --body-file "$text")
two=$(work story create --feature F1 --title "Reserve" --body-file "$text" --blocked-by 1)
printf '\nType: HITL\n' >> "$text"
three=$(work story create --feature F1 --title "Judge the look" --body-file "$text" --blocked-by "$one" --blocked-by "$two")
expect "a story has an address in the plan" "$base/club/plan/issues/1" "$one"
expect "a new story is in Todo" Todo "$(place 1)"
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
echo "Adds the search." > "$text"
pr=$(work pr create --title "feat: search" --body-file "$text" --story "$one" 2> "$XDG_CONFIG_HOME/notes")
expect "the pull request is in the code repo" "$base/club/app/pulls/1" "$pr"
expect "the owner is asked for a review" "owner" \
    "$(agent_api GET /repos/club/app/pulls/1 | jq -r '.requested_reviewers | map(.login) | join(",")')$(cat "$XDG_CONFIG_HOME/notes")"
expect "the story has its pull request" "[\"review\",\"$pr\"]" "$(stories '.[0] | [.status, .pr]')"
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

[[ $errors -eq 0 ]] || exit 1
echo "The round on Gitea passed."
