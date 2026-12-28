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
check_criterion "counts only the PRDs" \
    "has_row '3 open PRD(s) in acme'"
check_criterion "leaves out an issue that only mentions a PRD" \
    "! has_row 'Check before'"
check_criterion "sorts the PRDs newest first" \
    "[ \"\$(grep -oE '(newer|other repo|older)' <<< \"\$OUT\" | tr '\n' ' ')\" = 'newer other repo older ' ]"
check_criterion "summarises the slices of a PRD and escapes a pipe" \
    "has_row '| newer \\| piped | 1 of 7 | 1 PR open, 3 ready, 2 waiting | 2026-01-03 |'"
check_criterion "keeps PRDs with the same number in two repos apart" \
    "has_row '| other repo | no slices | none |'"
check_criterion "a slice with an open pull request" \
    "has_row '| Has a PR | PR #50 open |'"
check_criterion "a slice whose blocker is closed is ready" \
    "has_row '| Blocker is closed | ready |'"
check_criterion "a slice waits only on the blockers that are open" \
    "has_row '| Blocker is open | waiting on #11 |'"
check_criterion "a slice that a person has to do" \
    "has_row '| By hand | ready (by hand) |'"
check_criterion "a slice that says in a sentence that a person has to do it" \
    "has_row '| By hand in a sentence | ready (by hand) |'"
check_criterion "a slice blocked by something that is not an issue" \
    "has_row '| Blocked in words | waiting, see the issue |'"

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

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All list-prds tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
