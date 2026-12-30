#!/bin/bash

# Test suite for scripts/list-prds.sh and the list-prds skill. The script
# runs against a stub gh, so no network or login is needed.

SCRIPT="scripts/list-prds.sh"
ERRORS=0
STUB_DIR="$(mktemp -d)"
trap 'rm -rf "$STUB_DIR"' EXIT

check_criterion() {
    local name="$1"
    local check="$2"

    if eval "$check"; then
        echo "PASS: $name"
        return 0
    else
        echo "FAIL: $name"
        ERRORS=$((ERRORS + 1))
        return 1
    fi
}

cat > "$STUB_DIR/gh" <<'STUB'
#!/bin/bash
echo "$*" >> "$STUB_DIR/calls"
case "$*" in
    "repo view"*) echo "acme" ;;
    *is:open*)
        [[ -n "${STUB_FAIL:-}" ]] && { echo "gh: search failed" >&2; exit 1; }
        cat "$STUB_DIR/open.json" ;;
    *is:closed*) cat "$STUB_DIR/closed.json" ;;
    *) exit 2 ;;
esac
STUB
chmod +x "$STUB_DIR/gh"
export STUB_DIR

run_script() {
    PATH="$STUB_DIR:$PATH" bash "$SCRIPT" 2>&1
}

# issue <repo> <number> <title> <updated> [body] [linked PRs as JSON]
issue() {
    jq -n --arg repo "$1" --argjson n "$2" --arg title "$3" --arg updated "$4" \
        --arg body "${5:-}" --argjson prs "${6:-[]}" '
        {number: $n, title: $title, updatedAt: "\($updated)T00:00:00Z",
         url: "https://github.com/acme/\($repo)/issues/\($n)",
         body: $body, repository: {nameWithOwner: "acme/\($repo)"},
         closedByPullRequestsReferences: {nodes: $prs}}'
}

# page [count]: wraps the issues on stdin as one page of search results
page() {
    jq -s --argjson count "${1:-1}" \
        '[{data: {search: {issueCount: $count, pageInfo: {hasNextPage: false}, nodes: .}}}]'
}

slice_body() { # <parent> <blocked by>
    printf '## Parent\r\n\r\n%s\r\n\r\n## What to build\n\nSee #1.\n\n## Blocked by\n\n%s\n\n## Files\n\n- `a`\n' "$1" "$2"
}

{
    issue one 1 "PRD: older" 2026-01-01
    issue one 2 "PRD: newer | piped" 2026-01-03
    issue two 1 "PRD: other repo" 2026-01-02
    issue one 9 "Check before the PRD is closed" 2026-01-04
    issue one 10 "Has a PR" 2026-01-01 "$(slice_body '#2' 'None')" '[{"number": 50, "state": "OPEN", "isDraft": false}]'
    issue one 16 "Has a draft" 2026-01-01 "$(slice_body '#2' 'None')" '[{"number": 51, "state": "OPEN", "isDraft": true}]'
    issue one 11 "Blocker is closed" 2026-01-01 "$(slice_body '#2' '- Blocked by #20 (closes #9)')"
    issue one 12 "Blocker is open" 2026-01-01 "$(slice_body '#2 (follow-up to #1)' $'- Blocked by #20\n- Blocked by #11')"
    issue one 13 "By hand" 2026-01-01 "$(slice_body '#2' 'None — can start immediately')

**Type:** HITL"
    issue one 15 "By hand in a sentence" 2026-01-01 "$(slice_body '#2' 'None')

This is HITL: it needs a person."
    issue one 14 "Blocked in words" 2026-01-01 "$(slice_body '#2' 'The chart, which does not exist yet.')"
} | page > "$STUB_DIR/open.json"
{
    issue one 20 "Done" 2026-01-01 "$(slice_body '#2' 'None')"
    issue one 21 "Only mentions it" 2026-01-01 "$(slice_body 'Follows up on #2.' 'None')"
} | page > "$STUB_DIR/closed.json"
OUT="$(run_script)"

has_row() { grep -qF -- "$1" <<< "$OUT"; }

check_criterion "searches the open issues of the current repo's owner" \
    "grep -q 'user:acme is:issue is:open' '$STUB_DIR/calls'"
check_criterion "searches closed slices only in repos with an open PRD" \
    "grep -q 'repo:acme/one repo:acme/two is:issue is:closed' '$STUB_DIR/calls'"
header='| PRD | Title | Stories | Closed | To test | Being worked on | Left |'
check_criterion "prints one table with these columns, and nothing else" \
    "[ \"\$(head -n 1 <<< \"\$OUT\")\" = '$header' ] && ! grep -qv '^|' <<< \"\$OUT\""
check_criterion "lists the PRDs only, not their slices or other issues" \
    "! grep -qE 'Check before|Has a PR|Has a draft|Blocker is|By hand|Blocked in words' <<< \"\$OUT\" && [ \"\$(grep -c '^|' <<< \"\$OUT\")\" -eq 5 ]"
check_criterion "sorts the PRDs newest first" \
    "[ \"\$(grep -oE '(newer|other repo|older)' <<< \"\$OUT\" | tr '\n' ' ')\" = 'newer other repo older ' ]"
# the merge closes a slice on GitHub, so none of them waits to be tested
check_criterion "counts the closed slices, those with a pull request, a draft too, and those left, and escapes a pipe" \
    "has_row '| [one#2](https://github.com/acme/one/issues/2) | newer \\| piped | 8 | 1 | 0 | 2 | 5 |'"
check_criterion "keeps PRDs with the same number in two repos apart" \
    "has_row '| other repo | 0 | 0 | 0 | 0 | 0 |'"
issue one 1 "PRD: x" 2026-01-01 | page 1001 > "$STUB_DIR/open.json"
OUT="$(run_script)"
CODE=$?
check_criterion "more results than GitHub search returns is an error" \
    "[ $CODE -ne 0 ] && has_row 'more than 1000 issues match'"

page 0 < /dev/null > "$STUB_DIR/open.json"
OUT="$(run_script)"
check_criterion "says so when there are no PRDs" \
    "[ \"\$OUT\" = 'No open PRDs in acme.' ]"

OUT="$(STUB_FAIL=1 run_script)"
CODE=$?
check_criterion "a failed search fails the script and is not reported as no PRDs" \
    "[ $CODE -ne 0 ] && ! has_row 'No open PRDs'"

# --- Gitea: a stand-in for gt, and a PRD with stories in every state ---
gitea="$STUB_DIR/gitea"
mkdir -p "$gitea"
git -C "$gitea" init -q
git -C "$gitea" remote add origin http://gitea.test/club/app.git
echo '{"service": "gitea"}' > "$gitea/.skali.json"
cat > "$STUB_DIR/gt" <<'STUB'
#!/bin/bash
[[ "$1" == --version ]] && { echo "https://gitea.com/gitea/cli/releases/tag/v1"; exit 0; }
case "$2" in
    repos/club/plan) echo http://gitea.test/club/plan ;;
    "repos/club/plan/milestones?"*) cat "$STUB_DIR/milestones.json" ;;
    "orgs/club/projects?"*) echo '[[{"id": 1, "title": "Stories"}]]' ;;
    orgs/club/projects/1/columns)
        echo '[[{"id": 1, "title": "Todo"}, {"id": 2, "title": "In progress"}, {"id": 3, "title": "To test"}, {"id": 4, "title": "Done"}]]' ;;
    orgs/club/projects/1/columns/*/issues) cat "$STUB_DIR/column-$(cut -d/ -f6 <<< "$2").json" ;;
    "repos/club/plan/issues?"*) cat "$STUB_DIR/stories.json" ;;
    "repos/issues/search?type=pulls&state=open&owner=club&"*) cat "$STUB_DIR/pulls.json" ;;
    *) exit 2 ;;
esac
STUB
chmod +x "$STUB_DIR/gt"

# column <id> <story>...: the stories in a column of the board
column() {
    local id="$1"
    shift
    printf '%s\n' "$@" | jq -s '[map({number: ., repository: {full_name: "club/plan"}})]' > "$STUB_DIR/column-$id.json"
}
# story <number> <milestone> <state>
story() {
    jq -n --argjson n "$1" --argjson m "$2" --arg state "$3" '{number: $n, milestone: {id: $m}, state: $state}'
}
jq -n '[[{id: 1, title: "Borrow | a book", updated_at: "2026-01-02T00:00:00Z", open_issues: 9, closed_issues: 2},
    {id: 2, title: "Empty", updated_at: "2026-01-01T00:00:00Z", open_issues: 0, closed_issues: 0}]]' > "$STUB_DIR/milestones.json"
{
    story 1 1 closed
    story 2 1 closed  # closed, whatever the board says
    story 3 1 open    # in "To test"
    story 4 1 open    # in "Done", but not closed: still to be tested
    story 5 1 open    # in "In progress"
    story 6 1 open    # in "In progress", with a pull request
    story 7 1 open    # in "Todo", with a pull request
    story 8 1 open    # in "Todo"
    story 9 1 open    # not on the board
    story 10 1 open   # in "Todo": the pull request that names it is not its own
    story 11 1 open   # in "To test"
} | jq -s '[.]' > "$STUB_DIR/stories.json"
column 1 7 8 10
column 2 2 5 6
column 3 3 11
column 4 1 4
jq -n '[[{body: "Text\r\n\r\nFor club/plan#6\r\n"}, {body: "For club/plan#7", pull_request: {draft: true}},
    {body: "Follows For club/plan#10"}, {body: null}]]' > "$STUB_DIR/pulls.json"
run_gitea() {
    (cd "$gitea" && PATH="$STUB_DIR:$PATH" GITEA_CLI_CONFIG_DIR="$STUB_DIR/gt-config" "$OLDPWD/bin/skali-work" feature list 2>&1)
}
OUT="$(run_gitea)"
check_criterion "on Gitea it prints the same columns, and nothing else" \
    "[ \"\$(head -n 1 <<< \"\$OUT\")\" = '$header' ] && ! grep -qv '^|' <<< \"\$OUT\""
# story 7 is in "Todo" and its only pull request is a draft
check_criterion "counts stories closed, to test, being worked on and left, which add up to all of them" \
    "has_row '| [F1](http://gitea.test/club/plan/milestone/1) | Borrow \\| a book | 11 | 2 | 3 | 3 | 3 |'"
check_criterion "a PRD without stories" \
    "has_row '| Empty | 0 | 0 | 0 | 0 | 0 |'"

echo '[[]]' > "$STUB_DIR/milestones.json"
OUT="$(run_gitea)"
check_criterion "says so when there are no PRDs on Gitea" "[ \"\$OUT\" = 'No open PRDs in club.' ]"

check_criterion "the skill runs the script" \
    "grep -qxF 'skali-work feature list' skills/list-prds/SKILL.md && grep -qF '/../scripts/list-prds.sh' bin/skali-work"
check_criterion "the command includes the skill" \
    "grep -qF 'skills/list-prds/SKILL.md' commands/list-prds.md"
for f in skills/list-prds/SKILL.md commands/list-prds.md; do
    check_criterion "$f runs on haiku with low effort" \
        "grep -qx 'model: haiku' $f && grep -qx 'effort: low' $f"
done
check_criterion "Claude may invoke the command itself" \
    "! grep -q 'disable-model-invocation' commands/list-prds.md"

# the text of a file on one line, so that a phrase may wrap
says() { tr -s '\n ' ' ' < "$1" | grep -qF -- "$2"; }
columns='how many stories it has, and how many are closed, to test, being worked on and left'

for f in skills/list-prds/SKILL.md README.md; do
    check_criterion "$f says being worked on is with a pull request open, not in review" \
        "says $f 'in progress, or with a pull request open' && ! says $f 'with a pull request in review'"
done
check_criterion "the skill shows the table without adding details" \
    "says skills/list-prds/SKILL.md '$columns' && says skills/list-prds/SKILL.md 'Add no details: no story titles, no repos'"
check_criterion "the command and the README name the new counts" \
    "says commands/list-prds.md 'stories each has, closed, to test, being worked on and left' && says README.md '$columns'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All list-prds tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
