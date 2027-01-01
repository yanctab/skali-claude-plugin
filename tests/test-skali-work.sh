#!/bin/bash

# Test: bin/skali-work on GitHub, with a stand-in for gh, and the login on
# Gitea that a session gets. The Gitea side needs a real Gitea: just test-gitea.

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

# The stand-in writes down its arguments and the body file, "-" being stdin,
# and answers from files.
mkdir -p "$WORK/bin" "$WORK/home/.config/skali-agents"
cat > "$WORK/bin/gh" << 'FAKE'
#!/bin/bash
echo "$*" | sed -E 's#(--body-file) [^ ]+#\1 FILE#g' >> "$WORK/calls"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --body-file) if [[ "$2" == - ]]; then cat > "$WORK/body"; else cp "$2" "$WORK/body"; fi; shift ;;
        --add-reviewer) [[ -z "${REFUSE_REVIEWER:-}" ]] || exit 1 ;;
        --jq) filter="$2"; shift ;;
        issue | pr) what="$1 $2"; number="$3"; shift ;;
    esac
    shift
done
case "$what" in
    "issue create") echo "https://github.com/club/app/issues/20" ;;
    "pr create") echo "https://github.com/club/app/pull/30" ;;
    "issue list") cat "$WORK/issues.json" ;;
    "pr list") if [[ -n "${filter:-}" ]]; then jq -r "$filter" "$WORK/prs.json"; else cat "$WORK/prs.json"; fi ;;
    "issue view" | "pr view") jq -r "$filter" "$WORK/view-${number##*/}.json" ;;
esac
FAKE
chmod +x "$WORK/bin/gh"

git init -q "$WORK/repo"
git -C "$WORK/repo" remote add origin git@github.com:club/app.git
echo "The text." > "$WORK/text.md"
service() { echo "{\"service\": \"$1\"}" > "$WORK/repo/.skali.json"; }

work() {
    : > "$WORK/calls"
    (cd "$WORK/repo" && env -u GITEA_CLI_CONFIG_DIR WORK="$WORK" HOME="$WORK/home" XDG_CONFIG_HOME="$WORK/home/.config" \
        GIT_ALLOW_PROTOCOL=file \
        PATH="$WORK/bin:$PATH" REFUSE_REVIEWER="${REFUSE_REVIEWER:-}" "$ROOT/bin/skali-work" "$@" 2> "$WORK/notes")
}
maintainer() { echo "$1" > "$WORK/home/.config/skali-agents/maintainer"; }

# the repo says which service it uses; nothing is guessed
refused() { # <words of the reason>: and gh was not run
    ! work feature create --title x --body-file "$WORK/text.md" && grep -q "$1" "$WORK/notes" && [ ! -s "$WORK/calls" ]
}
check_criterion "a repo that does not say its service is refused" 'refused "does not say which service"'
service gitlab
check_criterion "an unknown service is refused" 'refused "must say"'
service gitea
check_criterion "a repo for Gitea with origin on GitHub is refused" 'refused "says gitea, but origin is on GitHub"'
service github
git -C "$WORK/repo" remote set-url origin http://gitea.localhost:3000/club/app.git
check_criterion "a repo for GitHub with origin on Gitea is refused" 'refused "says github, but origin is not"'
git -C "$WORK/repo" remote set-url origin git@github.com:club/app.git

check_criterion "it finds the repo on GitHub" '[ "$(work where)" = "github club/app" ]'

# gt says who it is on its first line and may still be writing when that is read
cat > "$WORK/bin/gt" << 'FAKE'
#!/bin/bash
echo "https://gitea.com/gitea/cli/releases/tag/v2.3.0"
head -c 200000 /dev/zero | tr '\0' x
FAKE
chmod +x "$WORK/bin/gt"
service gitea
git -C "$WORK/repo" remote set-url origin http://gitea.localhost:3000/club/app.git
check_criterion "gt is found when it writes more after the line that names it" '[ "$(work where)" = "gitea club/app, features and stories in club/plan" ]'
service github
git -C "$WORK/repo" remote set-url origin git@github.com:club/app.git
rm "$WORK/bin/gt"

# features and stories
maintainer ""
check_criterion "a feature is an issue with a PRD: title, and says that it is unassigned" \
    '[ "$(work feature create --title "Borrow a book" --body-file "$WORK/text.md")" = https://github.com/club/app/issues/20 ] &&
     grep -q "^issue create --title PRD: Borrow a book --body-file" "$WORK/calls" && ! grep -q assignee "$WORK/calls" && grep -q "Left unassigned" "$WORK/notes"'
maintainer mans
check_criterion "PRD: is not written twice, and the maintainer is the assignee" \
    'work feature create --title "PRD: tile hello" --body-file "$WORK/text.md" > /dev/null &&
     grep -q "^issue create --title PRD: tile hello .*--assignee mans$" "$WORK/calls" && [ ! -s "$WORK/notes" ]'
work story create --feature 10 --title Search --body-file "$WORK/text.md" --blocked-by 11 --blocked-by https://github.com/club/app/issues/12 > /dev/null
check_criterion "a story names its PRD and its blockers, where list-prds reads them" \
    '[ "$(cat "$WORK/body")" = "$(printf "## Parent\n\n#10\n\nThe text.\n\n\n## Blocked by\n\n- Blocked by #11\n- Blocked by #12")" ]'
work story create --feature 10 --title Search --body-file "$WORK/text.md" > /dev/null
check_criterion "a story without blockers can start" 'grep -q "^None — can start immediately" "$WORK/body"'
check_criterion "a slice for another repo is refused on GitHub, where it is an issue of that repo" \
    '! work story create --feature 10 --title x --body-file "$WORK/text.md" --repo other && [ ! -s "$WORK/calls" ] &&
     work story create --feature 10 --title x --body-file "$WORK/text.md" --repo app > /dev/null'
check_criterion "a type is accepted, and only one of the three" \
    '! work story create --feature 10 --title x --body-file "$WORK/text.md" --type idea && [ ! -s "$WORK/calls" ] &&
     work story create --feature 10 --title x --body-file "$WORK/text.md" --type bug > /dev/null'
check_criterion "a missing title is refused" '! work story create --feature 10 --body-file "$WORK/text.md" && [ ! -s "$WORK/calls" ]'
check_criterion "a missing PRD is refused" '! work story create --title x --body-file "$WORK/text.md" && [ ! -s "$WORK/calls" ]'

echo '{"title": "PRD: Borrow a book"}' > "$WORK/view-10.json"
echo '{"title": "Search"}' > "$WORK/view-11.json"
check_criterion "it tells a PRD from a story" \
    '[ "$(work kind 10)" = "$(printf "feature\tPRD: Borrow a book")" ] && [ "$(work kind 11)" = "$(printf "story\tSearch")" ]'

# the state of the stories
body() { printf '## Parent\r\n\r\n#%s\r\n\r\n%s\n\n## Blocked by\n\n%s\n\n## Files\n\n- see #99\n' "$1" "$3" "$2"; }
jq -n --arg a "$(body 10 None '')" --arg b "$(body '10 (the PRD)' '- Blocked by #11' '')" \
    --arg c "$(body 10 $'- Blocked by #12\n- Blocked by #50' '**Type:** HITL')" --arg d "$(body 100 None 'About #10')" '
    [{number: 13, title: "C", body: $c, state: "OPEN", url: "u13"}, {number: 11, title: "A", body: $a, state: "CLOSED", url: "u11"},
     {number: 12, title: "B", body: $b, state: "OPEN", url: "u12"}, {number: 14, title: "D", body: $d, state: "OPEN", url: "u14"}]' > "$WORK/issues.json"
echo '[{"url": "p1", "title": "One", "isDraft": false, "body": "Closes #12"}, {"url": "p2", "title": "Two", "isDraft": true, "body": "Closes #130, see #13"}]' > "$WORK/prs.json"
echo '{"state": "OPEN"}' > "$WORK/view-50.json"
check_criterion "only the stories of the PRD, with their state and what they wait for" \
    '[ "$(work feature stories 10 | jq -c "map([.number, .status, .by_hand, .blocked_by, .waits_for, .pr])")" = \
       "[[11,\"done\",false,[],[],null],[12,\"review\",false,[11],[],\"p1\"],[13,\"open\",true,[12,50],[12,50],null]]" ]'
check_criterion "each is for this repo" '[ "$(work feature stories 10 | jq "all(.here)")" = true ]'
work feature stories 10 > /dev/null
check_criterion "it takes few requests: two lists, and one for a blocker elsewhere" '[ "$(wc -l < "$WORK/calls")" -eq 3 ]'

cp "$WORK/issues.json" "$WORK/short.json"
jq 'map(.body += ("x" * 60000))' "$WORK/short.json" > "$WORK/issues.json"
check_criterion "slices with long texts are listed too" '[ "$(work feature stories 10 | jq length)" -eq 3 ]'
mv "$WORK/short.json" "$WORK/issues.json"

# a draft is not in review: its story is still being worked on
cp "$WORK/prs.json" "$WORK/all-prs.json"
status_of() { # <story> <draft of each of its open pull requests...>
    local number="$1"
    shift
    jq -n --arg n "$number" '[$ARGS.positional | to_entries[] |
        {url: "p\(.key + 1)", title: "t", isDraft: (.value == "true"), body: "Closes #\($n)"}]' \
        --args "$@" > "$WORK/prs.json"
    work feature stories 10 | jq -r --argjson n "$number" '.[] | select(.number == $n) | "\(.status) \(.pr)"'
}
check_criterion "a story whose open pull requests are all drafts is working, and keeps its pull request" \
    '[ "$(status_of 12 true)" = "working p1" ] && [ "$(status_of 12 true true)" = "working p1" ]'
check_criterion "one with a pull request that is not a draft is in review" \
    '[ "$(status_of 12 false)" = "review p1" ] && [[ "$(status_of 12 true false)" == review\ * ]] &&
     [[ "$(status_of 12 false true)" == review\ * ]]'
check_criterion "it names the pull request that is ready, also when a draft comes first" \
    '[ "$(status_of 12 true false)" = "review p2" ] && [ "$(status_of 12 false true)" = "review p1" ] &&
     [ "$(status_of 12 true false false)" = "review p2" ]'
check_criterion "a closed story is done also with a draft, and one without a pull request is open" \
    '[ "$(status_of 11 true)" = "done p1" ] && [ "$(status_of 12)" = "open null" ]'
mv "$WORK/all-prs.json" "$WORK/prs.json"

# pull requests
check_criterion "a pull request closes its story, and the maintainer is asked for a review" \
    '[ "$(work pr create --title "feat: a" --body-file "$WORK/text.md" --story 11)" = https://github.com/club/app/pull/30 ] &&
     tail -n 1 "$WORK/body" | grep -qx "Closes #11" && grep -q "^pr edit https://github.com/club/app/pull/30 --add-reviewer mans$" "$WORK/calls"'
for title in "Log in through Gitea and see your projects" "Language: the Theme page" "feat:no space" \
    "wip: a" "feat(Ui): a" "feat: $(printf 'x%.0s' {1..60})"; do
    check_criterion "a pull request titled \"${title:0:30}\" is refused, since main gets its title as commit subject" \
        '! work pr create --title "$title" --body-file "$WORK/text.md" && grep -q "Conventional Commit" "$WORK/notes" && [ ! -s "$WORK/calls" ]'
done
# 65 characters, so that the subject on main stays within 72 with " (#N)"
for title in "fix(ui): keep the theme" "chore(release)!: drop v1" "docs: a" "feat: $(printf 'x%.0s' {1..59})"; do
    check_criterion "a pull request titled \"${title:0:30}\" is opened" \
        'work pr create --title "$title" --body-file "$WORK/text.md" --draft > /dev/null'
done
check_criterion "a draft gets no reviewer" \
    'work pr create --title "feat: a" --body-file "$WORK/text.md" --draft > /dev/null && grep -q "^pr create --draft" "$WORK/calls" && ! grep -q "pr edit" "$WORK/calls"'
REFUSE_REVIEWER=1
check_criterion "it stays open without a reviewer when GitHub refuses the maintainer, and says so" \
    '[ "$(work pr create --title "feat: a" --body-file "$WORK/text.md")" = https://github.com/club/app/pull/30 ] && grep -q "opened by the maintainer" "$WORK/notes"'
REFUSE_REVIEWER=""
maintainer ""
check_criterion "and when no maintainer name is set" \
    'work pr create --title "feat: a" --body-file "$WORK/text.md" > /dev/null && grep -q "no maintainer name is set" "$WORK/notes"'
maintainer mans
printf '## Summary\n\nA "quoted" text, with $HOME and `code`.\n\n## Not verified\n\n- nothing\n' > "$WORK/long.md"
check_criterion "a body of several lines arrives whole, with the line that closes its story" \
    'work pr create --title "feat: a" --body-file "$WORK/long.md" --story 11 > /dev/null &&
     cmp -s "$WORK/body" <(cat "$WORK/long.md"; printf "\n\nCloses #11\n")'
: > "$WORK/empty.md"
printf ' \n\t\r\n\n' > "$WORK/blank.md"
no_body() { # <body file> <more arguments...>: refused with exit 2, and gh was not run
    local file="$1" code=0
    shift
    work pr create --title "feat: a" --body-file "$file" "$@" || code=$?
    [ "$code" -eq 2 ] && grep -q "is empty" "$WORK/notes" && [ ! -s "$WORK/calls" ]
}
check_criterion "a pull request with an empty body is refused, also with a story" \
    'no_body "$WORK/empty.md" && no_body "$WORK/empty.md" --story 11 && no_body "$WORK/empty.md" --draft'
check_criterion "and one with only whitespace" 'no_body "$WORK/blank.md" --story 11'
check_criterion "a body that can be read only once arrives too" \
    'work pr create --title "feat: a" --body-file <(echo "Read once.") > /dev/null && [ "$(cat "$WORK/body")" = "Read once." ]'
no_text() { # <feature or story> <body file>: refused with exit 2, and gh was not run
    local code=0 more=()
    [[ "$1" == story ]] && more=(--feature 10)
    work "$1" create --title "Borrow a book" --body-file "$2" "${more[@]}" || code=$?
    [ "$code" -eq 2 ] && grep -q "is empty" "$WORK/notes" && [ ! -s "$WORK/calls" ]
}
check_criterion "a feature or a story with an empty body is refused" \
    'no_text feature "$WORK/empty.md" && no_text story "$WORK/empty.md"'
check_criterion "and one with only whitespace" 'no_text feature "$WORK/blank.md" && no_text story "$WORK/blank.md"'
check_criterion "a feature body that can be read only once arrives whole" \
    'work feature create --title "Borrow a book" --body-file <(cat "$WORK/long.md") > /dev/null && cmp -s "$WORK/body" "$WORK/long.md"'
check_criterion "and a story body" \
    'work story create --feature 10 --title Search --body-file <(cat "$WORK/long.md") > /dev/null && [[ "$(cat "$WORK/body")" == *"$(cat "$WORK/long.md")"* ]]'
check_criterion "GitHub's open pull requests are listed" \
    '[ "$(work pr list)" = "$(printf "p1\tready\tOne\np2\tdraft\tTwo")" ]'
pull() { # <mergeable> <check> [draft state]
    jq -n --arg m "$1" --argjson c "$2" --arg s "${3:-OPEN}" '{url: "u", title: "t", body: "b", author: {login: "bot"}, state: $s,
        isDraft: true, headRefOid: "abc", mergeable: $m, statusCheckRollup: $c}' > "$WORK/view-30.json"
}
url=https://github.com/club/app/pull/30
green='{"status": "COMPLETED", "conclusion": "SUCCESS"}'
check_view() { work pr view "$url" | jq -r '"\(.checks) \(.conflicts)"'; }
pull MERGEABLE "[$green, {\"state\": \"SUCCESS\"}]"
check_criterion "green CI and no conflicts are seen" '[ "$(check_view)" = "passed no" ]'
check_criterion "pr view on GitHub has the fields it had before, and no more" \
    '[ "$(work pr view "$url" | jq -c .)" = "{\"url\":\"u\",\"title\":\"t\",\"author\":\"bot\",\"state\":\"OPEN\",\"draft\":true,\"commit\":\"abc\",\"checks\":\"passed\",\"conflicts\":\"no\",\"body\":\"b\"}" ]'
check_criterion "it is then marked ready, and the maintainer is asked" \
    'work pr ready "$url" && grep -qx "pr ready $url" "$WORK/calls" && grep -qx "pr edit $url --add-reviewer mans" "$WORK/calls"'
not_ready() { # <words of the reason>
    ! work pr ready "$url" && grep -q "$1" "$WORK/notes" && ! grep -q "^pr ready" "$WORK/calls"
}
pull MERGEABLE "[$green, {\"status\": \"IN_PROGRESS\", \"conclusion\": \"\"}]"
check_criterion "not while CI runs" 'not_ready running'
pull MERGEABLE "[$green, {\"status\": \"COMPLETED\", \"conclusion\": \"FAILURE\"}]"
check_criterion "not when CI failed" 'not_ready failed'
pull MERGEABLE "[]"
check_criterion "not without CI" 'not_ready not-run'
pull CONFLICTING "[$green]"
check_criterion "not with a conflict" 'not_ready "conflicts with main"'
pull UNKNOWN "[$green]"
check_criterion "not when a conflict is not known yet" 'not_ready "not known yet"'
pull MERGEABLE "[$green]" MERGED
check_criterion "not when it is merged" 'not_ready "not open"'
check_criterion "it can be made a draft again" 'work pr draft "$url" && grep -qx "pr ready $url --undo" "$WORK/calls"'
check_criterion "the check is Gitea's; GitHub has CI" '! work pr check "$url" && [ ! -s "$WORK/calls" ]'
check_criterion "a test closes or moves nothing on GitHub" \
    '! work story pass 11 && ! work story fail 11 --body-file "$WORK/text.md" && [ ! -s "$WORK/calls" ]'
check_criterion "GitHub has no board: starting a story asks nothing" 'work story start 11 && [ ! -s "$WORK/calls" ]'

# a pull request's title and description are replaced
echo '{"body": "Old text.\r\n\r\nCloses #11\r\n"}' > "$WORK/view-30.json"
check_criterion "pr edit replaces the title and the description from a file" \
    'work pr edit "$url" --title "fix: b" --body-file "$WORK/long.md" && grep -q "^pr edit $url --title fix: b --body-file" "$WORK/calls" &&
     head -n 1 "$WORK/body" | grep -qx "## Summary"'
check_criterion "and keeps the line that closes its story" '[ "$(tail -n 1 "$WORK/body")" = "Closes #11" ]'
printf 'New.\n\nCloses #11\n' > "$WORK/new.md"
check_criterion "which is not written twice" \
    'work pr edit "$url" --title "fix: b" --body-file "$WORK/new.md" && cmp -s "$WORK/body" "$WORK/new.md"'
check_criterion "it refuses a title that is no Conventional Commit, and an empty description" \
    '! work pr edit "$url" --title "Better words" --body-file "$WORK/new.md" && [ ! -s "$WORK/calls" ] &&
     ! work pr edit "$url" --title "fix: b" --body-file "$WORK/empty.md" && [ ! -s "$WORK/calls" ]'
check_criterion "and an option that only belongs to pr create" \
    '! work pr edit "$url" --title "fix: b" --body-file "$WORK/new.md" --draft && [ ! -s "$WORK/calls" ]'

# files are attached to a comment
: > "$WORK/a.png"
: > "$WORK/b b.png"
check_criterion "pr comment adds a comment with the files attached" \
    'work pr comment "$url" --attach "$WORK/a.png" "$WORK/b b.png" &&
     grep -qx "pr comment $url --body-file FILE --attach $WORK/a.png --attach $WORK/b b.png" "$WORK/calls" &&
     [ "$(cat "$WORK/body")" = "Attached: a.png, b b.png" ]'
printf 'The menu at 360 px.\n' > "$WORK/note.md"
check_criterion "with --body-file its text is the comment, above the files" \
    'work pr comment "$url" --body-file "$WORK/note.md" --attach "$WORK/a.png" &&
     grep -qx "pr comment $url --body-file FILE --attach $WORK/a.png" "$WORK/calls" &&
     [ "$(cat "$WORK/body")" = "The menu at 360 px." ]'
no_comment() { # <arguments of pr comment...>: exit 2, and nothing was asked
    local code=0
    work pr comment "$@" || code=$?
    [ "$code" -eq 2 ] && [ ! -s "$WORK/calls" ]
}
check_criterion "not without a file, or with one that cannot be read" \
    'no_comment "$url" && no_comment "$url" --attach && no_comment "$url" "$WORK/a.png" &&
     no_comment "$url" --attach "$WORK/a.png" "$WORK/none.png" && no_comment "$url" --attach "$WORK"'
says_attach_is_missing() { # <arguments of pr comment...>: one line, and nothing was asked
    no_comment "$@" && [ "$(wc -l < "$WORK/notes")" -eq 1 ] &&
    grep -q "needs at least one --attach <file>.*skali-work story comment <ref> --body-file <f>.*Nothing was done" "$WORK/notes"
}
check_criterion "without --attach it says in one line what is missing and what to use instead" \
    'says_attach_is_missing "$url" --body-file "$WORK/note.md" && says_attach_is_missing "$url" &&
     says_attach_is_missing "$url" "$WORK/a.png"'
check_criterion "not with a text file that is missing or empty, or --body-file after the files" \
    'no_comment "$url" --body-file "$WORK/none.md" --attach "$WORK/a.png" &&
     no_comment "$url" --body-file "$WORK/empty.md" --attach "$WORK/a.png" &&
     no_comment "$url" --body-file --attach "$WORK/a.png" &&
     no_comment "$url" --attach "$WORK/a.png" --body-file "$WORK/note.md"'

another_host() { # <address>: pr edit and pr comment refuse it, as session set does
    local code=0
    work pr edit "$1" --title "fix: b" --body-file "$WORK/new.md" || code=$?
    [ "$code" -eq 2 ] && grep -q "Nothing was done" "$WORK/notes" && ! grep -qE "PATCH|^pr " "$WORK/calls" || return 1
    code=0
    work pr comment "$1" --attach "$WORK/a.png" || code=$?
    [ "$code" -eq 2 ] && grep -q "Nothing was done" "$WORK/notes" && ! grep -qE "PATCH|^pr " "$WORK/calls"
}
check_criterion "a pull request elsewhere is refused on GitHub" \
    'another_host https://example.org/club/app/pull/30 && another_host "http://gitea.localhost:3000/club/app/pulls/30"'

# a comment on a story, such as the design that was chosen
check_criterion "story comment writes the text on the story, from its number" \
    'work story comment 11 --body-file "$WORK/note.md" &&
     grep -qx "issue comment https://github.com/club/app/issues/11 --body-file FILE" "$WORK/calls" &&
     [ "$(cat "$WORK/body")" = "The menu at 360 px." ]'
check_criterion "and attaches the files" \
    'work story comment https://github.com/club/app/issues/11 --body-file "$WORK/note.md" --attach "$WORK/a.png" "$WORK/b b.png" &&
     grep -qx "issue comment https://github.com/club/app/issues/11 --body-file FILE --attach $WORK/a.png --attach $WORK/b b.png" "$WORK/calls" &&
     [ "$(cat "$WORK/body")" = "The menu at 360 px." ]'
no_story_comment() { # <arguments of story comment...>: exit 2, and nothing was written
    local code=0
    work story comment "$@" || code=$?
    [ "$code" -eq 2 ] && ! grep -q " comment " "$WORK/calls"
}
check_criterion "a story comment needs its text, and files that can be read" \
    'no_story_comment 11 && no_story_comment 11 --attach "$WORK/a.png" &&
     no_story_comment 11 --body-file "$WORK/empty.md" &&
     no_story_comment 11 --body-file "$WORK/note.md" --attach &&
     no_story_comment 11 --body-file "$WORK/note.md" --attach "$WORK/none.png"'
check_criterion "and a story of this repo's service, not a pull request" \
    'no_story_comment "$url" --body-file "$WORK/note.md" &&
     no_story_comment https://example.org/club/app/issues/11 --body-file "$WORK/note.md"'

# more than Linux takes as one argument (128 KiB)
{ head -c 200000 /dev/zero | tr '\0' x; echo; } > "$WORK/long.md"
long_comment() { # <arguments of skali-work...>: the whole text arrives
    rm -f "$WORK/body"
    work "$@" --body-file "$WORK/long.md" --attach "$WORK/a.png" && cmp -s "$WORK/body" <(printf '%s' "$(cat "$WORK/long.md")")
}
check_criterion "pr comment and story comment post a text over 128 KiB on GitHub" \
    'long_comment pr comment "$url" && long_comment story comment 11'

# the same on Gitea, with a stand-in for gt
cat > "$WORK/bin/gt" << 'FAKE'
#!/bin/bash
[[ "$1" != --version ]] || { echo "https://gitea.com/gitea/cli/releases/tag/v2.3.0"; exit; }
echo "$*" >> "$WORK/calls"
case "$*" in
    *" --body-file -"*) cat > "$WORK/body" ;;
    "api repos/club/plan --jq .html_url") echo "http://gitea.localhost:3000/club/plan" ;;
    "api repos/club/app/pulls/30") cat "$WORK/pull.json" ;;
    "api -X PATCH repos/club/app/pulls/30 --input -") cat > "$WORK/sent" ;;
esac
FAKE
chmod +x "$WORK/bin/gt"
service gitea
git -C "$WORK/repo" remote set-url origin http://gitea.localhost:3000/club/app.git
gitea_url=http://gitea.localhost:3000/club/app/pulls/30
printf 'New.\n' > "$WORK/new.md"
jq -n '{draft: false, body: "Old.\n\n\nFor club/plan#11\n"}' > "$WORK/pull.json"
check_criterion "pr edit replaces them on Gitea too, and keeps the line that names its story" \
    'work pr edit "$gitea_url" --title "fix: b" --body-file "$WORK/new.md" &&
     [ "$(jq -r .title "$WORK/sent")" = "fix: b" ] && [ "$(jq -r .body "$WORK/sent")" = "$(printf "New.\n\n\nFor club/plan#11")" ]'
jq -n '{draft: true, body: ""}' > "$WORK/pull.json"
check_criterion "a draft stays a draft, which Gitea tells by its title" \
    'work pr edit "$gitea_url" --title "fix: b" --body-file "$WORK/new.md" && [ "$(jq -r .title "$WORK/sent")" = "WIP: fix: b" ]'
check_criterion "pr comment attaches the files on Gitea too" \
    'work pr comment "$gitea_url" --attach "$WORK/a.png" --attach "$WORK/b b.png" &&
     grep -qx "pr comment create $gitea_url --body-file - --attachment $WORK/a.png --attachment $WORK/b b.png" "$WORK/calls" &&
     [ "$(cat "$WORK/body")" = "Attached: a.png, b b.png" ]'
check_criterion "and with its text on Gitea" \
    'work pr comment "$gitea_url" --body-file "$WORK/note.md" --attach "$WORK/a.png" &&
     grep -qx "pr comment create $gitea_url --body-file - --attachment $WORK/a.png" "$WORK/calls" &&
     [ "$(cat "$WORK/body")" = "The menu at 360 px." ]'
check_criterion "story comment writes on the story in the plan on Gitea" \
    'work story comment 11 --body-file "$WORK/note.md" --attach "$WORK/a.png" &&
     grep -qx "issue comment create http://gitea.localhost:3000/club/plan/issues/11 --body-file - --attachment $WORK/a.png" "$WORK/calls" &&
     [ "$(cat "$WORK/body")" = "The menu at 360 px." ]'
check_criterion "both post a text over 128 KiB on Gitea" \
    'long_comment pr comment "$gitea_url" && long_comment story comment 11'
check_criterion "and not on one elsewhere" \
    'no_story_comment http://elsewhere.example/club/plan/issues/11 --body-file "$WORK/note.md"'
check_criterion "and on Gitea, also with the same path" \
    'another_host http://elsewhere.example/club/app/pulls/30 && grep -q "is not on this repo.s Gitea, http://gitea.localhost:3000" "$WORK/notes" &&
     another_host https://github.com/club/app/pull/30'
# more than Linux takes as one argument (128 KiB). The stand-in answers each
# list from a file named after its path, as gt does with --paginate --slurp.
mkdir -p "$WORK/api"
cat > "$WORK/bin/gt" << 'FAKE'
#!/bin/bash
[[ "$1" != --version ]] || { echo "https://gitea.com/gitea/cli/releases/tag/v2.3.0"; exit; }
file() { echo "$WORK/api/${1//[\/?&=]/_}"; }
case "$*" in
    "api "*" --paginate --slurp") if [[ -f "$(file "$2")" ]]; then jq -s . "$(file "$2")"; else echo '[[]]'; fi ;;
    "api "*" --jq "*) jq -r "$4" "$(file "$2")" ;;
    "api -X PATCH "*) cat > "$WORK/sent" ;;
    "api "*) cat "$(file "$2")" ;;
esac
FAKE
chmod +x "$WORK/bin/gt"
answer() { # <path> <jq program that prints what Gitea answers>
    jq -n "$2" > "$WORK/api/${1//[\/?&=]/_}"
}
answer repos/club/plan '{html_url: "http://gitea.localhost:3000/club/plan"}'
answer repos/club/plan/issues/57 '{number: 57, title: "Big", state: "open", html_url: "u57", labels: [], body: ("b" * 200000)}'
answer repos/club/plan/issues/57/dependencies '[range(1; 16) | {number: ., title: "T\(.)", state: "open", body: ("x" * 10000)}]'
answer repos/club/plan/issues/57/comments '[{user: {login: "owner"}, body: ("c" * 200000)}]'
check_criterion "story view shows a story whose blockers, body and comments are each too long for an argument" \
    'work story view 57 > "$WORK/out" && grep -q "^blocked by:.#1 T1 (open), .*#15 T15 (open)$" "$WORK/out" &&
     [ "$(wc -c < "$WORK/out")" -gt 400000 ]'

answer 'orgs/club/projects?state=open' '[{id: 1, title: "Stories"}]'
answer orgs/club/projects/1/columns '[{id: 2, title: "Todo"}]'
# a board with so many stories that the column of each is too long together
answer orgs/club/projects/1/columns/2/issues \
    '[range(1; 12001) | {number: ., repository: {full_name: "club/plan"}}]'
answer 'repos/club/plan/issues?state=all&type=issues&limit=50' '[range(1; 4) | {number: ., state: "open",
    title: ("t" * 70000), body: ("b" * 200000), html_url: "u\(.)", labels: [], milestone: {id: 3}}]'
answer repos/club/plan/issues/2/dependencies '[{number: 1, state: "open", body: ("x" * 200000)}]'
check_criterion "feature stories lists a feature whose stories, board and blockers are too long for an argument" \
    '[ "$(work feature stories F3 | jq -c "map([.number, .status, .waits_for, (.title | length)])")" = \
       "[[1,\"open\",[],70000],[2,\"open\",[1],70000],[3,\"open\",[],70000]]" ]'
answer 'repos/club/plan/milestones?state=open' '[{id: 3, title: "Big feature", updated_at: "2026-01-01"}]'
check_criterion "feature list counts them on such a board" \
    'work feature list > "$WORK/out" && grep -q "| Big feature | 3 | 0 | 0 | 0 | 3 |$" "$WORK/out"'
answer repos/club/app/pulls/30 '{title: "t", body: "b", html_url: "u30", state: "open", merged: false, draft: false,
    user: {login: "bot"}, head: {sha: "abc"}, base: {repo: {full_name: "club/app"}}}'
answer repos/club/app/statuses/abc '[range(1; 201) | {id: ., context: "just lint and test", status: "success",
    description: "passed with main def", creator: {login: "bot", description: ("x" * 1000)}}]'
check_criterion "pr view reads a commit whose statuses are too long for an argument" \
    '[ "$(work pr view "$gitea_url" | jq -r .checks)" = passed ]'
{ echo "Context: $(head -c 200000 /dev/zero | tr '\0' x)"; echo "Question: a or b?"; } > "$WORK/question.md"
answer repos/club/app/issues/30 '{body: "Text."}'
check_criterion "question add takes a question that is too long for an argument" \
    '[ "$(work question add "$gitea_url" --title which --body-file "$WORK/question.md")" = app#30-Q1 ] &&
     [ "$(jq -r .body "$WORK/sent")" = "$(printf "Text.\n\n## Questions\n\n### Q1: which\n"; cat "$WORK/question.md")" ]'
answer repos/club/app/issues/30 '{body: "## Questions\n\n### Q1: which\nContext: c\nQuestion: a or b?\n"}'
check_criterion "and question answer such an answer" \
    'work question answer "$gitea_url" Q1 --body-file "$WORK/question.md" &&
     [ "$(jq -r .body "$WORK/sent" | grep -A 1 "^Answer: ")" = "Answer: $(cat "$WORK/question.md")" ]'

service github
git -C "$WORK/repo" remote set-url origin git@github.com:club/app.git
rm "$WORK/bin/gt"

# the login of a session on Gitea
mkdir -p "$WORK/home/.config/skali-factory/gt"
printf 'version: "1"\nhosts:\n    http://gitea.localhost:3000:\n        user: agent\n        users:\n            agent:\n                auth_method: token\n' \
    > "$WORK/home/.config/skali-factory/gt/hosts.yml"
printf '#!/bin/bash\n[ "$1 $2 $3" = "auth git-credential get" ] && printf "username=agent\\npassword=gitea-secret\\n"\n' > "$WORK/bin/gt"
chmod +x "$WORK/bin/gt"
session() { # <command>: in a session that started in the repo
    : > "$WORK/env"
    (cd "$WORK/repo" && env -i HOME="$WORK/home" PATH="$WORK/bin:$PATH" WORK="$WORK" GIT_CONFIG_NOSYSTEM=1 bash -c '
        CLAUDE_ENV_FILE="$WORK/env" bash "$1/hooks/agents-account.sh" < /dev/null > "$WORK/said"
        source "$WORK/env"; eval "$2"' _ "$ROOT" "$1")
}
fill='printf "protocol=http\nhost=gitea.localhost:3000\n\n" | git credential fill'
check_criterion "a session's git logs in to Gitea with gt" 'session "$fill" | grep -qx password=gitea-secret'
check_criterion "and gt uses the agents' login" '[ "$(session "echo \$GITEA_CLI_CONFIG_DIR")" = "$WORK/home/.config/skali-factory/gt" ]'
check_criterion "a repo on GitHub hears nothing of Gitea" '! grep -q Gitea "$WORK/said"'
git -C "$WORK/repo" remote set-url origin http://gitea.localhost:3000/club/app.git
session true
check_criterion "a repo on Gitea is told to use skali-work" 'grep -q "works as .agent.\. Use skali-work" "$WORK/said"'
# the developer uses SSH; a session must not push with their key
remote_in_session() { # <origin>: what git uses in a session
    git -C "$WORK/repo" remote set-url origin "$1"
    session "git remote get-url --push origin"
}
check_criterion "a session goes over http when origin uses SSH, and is told so" \
    '[ "$(remote_in_session ssh://git@gitea.localhost:2222/club/app.git)" = http://gitea.localhost:3000/club/app.git ] && grep -q "works as .agent." "$WORK/said"'
check_criterion "also on another port" \
    '[ "$(remote_in_session ssh://git@gitea.localhost:2022/club/app.git)" = http://gitea.localhost:3000/club/app.git ]'
check_criterion "also for another repo than the one the session started in" \
    '[ "$(session "git ls-remote --get-url ssh://git@gitea.localhost:2222/club/other.git")" = http://gitea.localhost:3000/club/other.git ]'
check_criterion "skali-work then knows which Gitea it is" \
    'remote_in_session ssh://git@gitea.localhost:2222/club/app.git > /dev/null; [ "$(session "git remote get-url origin")" = http://gitea.localhost:3000/club/app.git ]'
check_criterion "another SSH server is left alone" \
    '[ "$(remote_in_session ssh://git@example.org:2222/club/app.git)" = ssh://git@example.org:2222/club/app.git ]'
git -C "$WORK/repo" remote set-url origin http://gitea.localhost:3000/club/app.git
printf 'github.com:\n    oauth_token: github-secret\n    user: bot\n' > "$WORK/home/.config/skali-agents/hosts" &&
    mkdir -p "$WORK/home/.config/skali-agents/gh" && mv "$WORK/home/.config/skali-agents/hosts" "$WORK/home/.config/skali-agents/gh/hosts.yml"
check_criterion "both logins work side by side" \
    'session "$fill" | grep -qx password=gitea-secret && [ "$(session "git config --get-all credential.https://github.com.helper | tail -n 1")" = "!gh auth git-credential" ]'

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All skali-work tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
