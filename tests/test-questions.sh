#!/bin/bash

# Test suite for "skali-work question ..." and the open skill. The commands run
# against stand-ins for the clients of Gitea and GitHub, which keep each issue
# and pull request in a file. A real Gitea: just test-gitea.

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

mkdir -p "$WORK/bin" "$WORK/items"
# one file for each issue or pull request, <repo>-<number>.json, for both
cat > "$WORK/bin/gt" << 'FAKE'
#!/bin/bash
[[ "$1" == --version ]] && { echo "https://gitea.com/gitea/cli/releases/tag/v1"; exit 0; }
[[ "$1" == api ]] || exit 2
shift
method=GET
[[ "$1" != -X ]] || { method="$2"; shift 2; }
path="$1"
item() { IFS=/ read -r _ _ repo _ number <<< "$path"; echo "$WORK/items/$repo-$number.json"; }
case "$method $path" in
    "GET repos/issues/search?state=open&owner=club&"*)
        jq -s '[[.[] | select(.state == "open")]]' "$WORK"/items/*.json ;;
    "GET repos/club/"*"/pulls/"*) cat "$(item)" ;;
    "PATCH repos/club/"*"/pulls/"*)
        file="$(item)"
        jq --argjson change "$(cat)" '. + $change' "$file" > "$file.new" && mv "$file.new" "$file" ;;
    "GET repos/club/plan") echo "http://gitea.test/club/plan" ;;
    "GET repos/club/"*"/issues/"*) cat "$(item)" 2> /dev/null || { echo "gt: 404 $path" >&2; exit 1; } ;;
    "PATCH repos/club/"*"/issues/"*)
        file="$(item)"
        echo "$path" >> "$WORK/patched"
        jq --argjson change "$(cat)" '. + $change' "$file" > "$file.new" && mv "$file.new" "$file" ;;
    *) echo "gt: not known: $method $path" >&2; exit 2 ;;
esac
FAKE
chmod +x "$WORK/bin/gt"

git init -q "$WORK/repo"
git -C "$WORK/repo" remote add origin http://gitea.test/club/app.git
echo '{"service": "gitea"}' > "$WORK/repo/.skali.json"
work() {
    (cd "$WORK/repo" && env WORK="$WORK" GITEA_CLI_CONFIG_DIR="$WORK/gt-config" \
        PATH="$WORK/bin:$PATH" "$ROOT/bin/skali-work" "$@" 2> "$WORK/notes")
}
# item <repo> <number> <pull request: true|false> <title> <body>
item() {
    local kind=issues
    ! $3 || kind=pulls
    jq -n --arg repo "club/$1" --argjson number "$2" --argjson pr "$3" --arg title "$4" --arg body "$5" \
        --arg url "http://gitea.test/club/$1/$kind/$2" \
        '{number: $number, title: $title, body: $body, html_url: $url, state: "open",
          repository: {full_name: $repo}, pull_request: (if $pr then {draft: false} else null end)}' \
        > "$WORK/items/$1-$2.json"
}
body_of() { jq -j .body "$WORK/items/$1.json"; }

# --- the list ---
item app 9 false "An issue without questions" "Just text."
check_criterion "without open questions the list says so" '[ "$(work question list)" = "No open questions." ]'

pr_body='## Summary

Adds the search. The format is:

```
## Questions
### Q7: an example
Question: not one
```

## Questions

### Q1: an empty search shows nothing
Context: the search page is built, see
http://gitea.test/club/app/pulls/3
Options: a hint / all books. Recommended: a hint, it is cheap
Question: What should an empty search show?

### Q2 (answered): the name
Context: the page needs a name
Question: Search or Find?
Answer: Find

For club/plan#4'
item app 3 true "WIP: feat: search books" "$pr_body"
item plan 4 false "Search for a book" $'## What to build\r\n\r\nSearch.\r\n\r\n## Questions\r\n### Q1: who may search\r\nContext: the story does not say\r\nQuestion: Members only?\r\n'
list="$(work question list)"
expected='app#3 Q1: an empty search shows nothing
About: pull request "feat: search books", http://gitea.test/club/app/pulls/3
Context: the search page is built, see
http://gitea.test/club/app/pulls/3
Options: a hint / all books. Recommended: a hint, it is cheap
Question: What should an empty search show?

plan#4 Q1: who may search
About: story "Search for a book", http://gitea.test/club/plan/issues/4
Context: the story does not say
Question: Members only?'
check_criterion "it lists each open question of the pull requests and stories, with what it is about" \
    '[ "$list" = "$expected" ]'

item app 4 false "Sort the books" $'## Questions\n### Q1: the order\nContext: c\nRecommended: by title\nOptions: title / author\nQuestion: title or author?'
expected='app#4 Q1: the order
About: story "Sort the books", http://gitea.test/club/app/issues/4
Context: c
Options: title / author
Recommended: by title
Question: title or author?'
check_criterion "it shows the options and the recommendation, between the context and the question" \
    '[ "$(work question list | grep -A5 "^app#4 Q1")" = "$expected" ]'
rm "$WORK/items/app-4.json"

# --- one question in full ---
view="$(work question view app#3-Q1)"
expected='app#3 Q1: an empty search shows nothing
About: pull request "feat: search books", http://gitea.test/club/app/pulls/3
Story: http://gitea.test/club/plan/issues/4

Context: the search page is built, see
http://gitea.test/club/app/pulls/3
Options: a hint / all books. Recommended: a hint, it is cheap
Question: What should an empty search show?'
check_criterion "view shows the context, the options, the recommendation and the links" '[ "$view" = "$expected" ]'
check_criterion "an answered one can still be read, with its answer" \
    '[ "$(work question view app#3-Q2 | head -n 1)" = "app#3 Q2 (answered): the name" ] && work question view app#3-Q2 | grep -qx "Answer: Find"'
check_criterion "a question that does not exist is refused, and so is another form of id" \
    '! work question view app#3-Q9 && grep -q "there is no question" "$WORK/notes" && ! work question view app3 && grep -q "not a question" "$WORK/notes"'

# --- answering ---
printf 'Show a hint,\n\nand a link.\n' > "$WORK/answer"
before="$(body_of app-3)"
check_criterion "an answer is recorded on a pull request" \
    'work question answer http://gitea.test/club/app/pulls/3 Q1 --body-file "$WORK/answer"'
expected="${before/'### Q1: an empty'/'### Q1 (answered): an empty'}"
expected="${expected/$'show?\n'/$'show?\nAnswer: Show a hint,\nand a link.\n'}"
check_criterion "only the heading changes, and the answer is added after the question" \
    '[ "$(body_of app-3)" = "$expected" ]'
check_criterion "the title is not changed, so a draft stays one" \
    '[ "$(jq -r .title "$WORK/items/app-3.json")" = "WIP: feat: search books" ]'
check_criterion "it is no longer listed" '! work question list | grep -q "app#3"'
check_criterion "one that is answered is not answered again" \
    '! work question answer http://gitea.test/club/app/pulls/3 Q1 --body-file "$WORK/answer" && grep -q "no open question Q1" "$WORK/notes"'
# --- changing an answer ---
item app 8 true "feat: z" $'## Questions\n\n### Q1 (answered): colour\nContext: c\nQuestion: which?\nAnswer: red,\nas before\n\n### Q2: size\nContext: c\nQuestion: big?'
echo "blue" > "$WORK/changed"
change() { work question answer http://gitea.test/club/app/pulls/8 "$1" --body-file "$WORK/changed" --change; }
today="$(date +%F)"
check_criterion "with --change a new answer is added under the old one, dated" \
    'change Q1 && [ "$(body_of app-8)" = "$(printf "## Questions\n\n### Q1 (answered): colour\nContext: c\nQuestion: which?\nAnswer: red,\nas before\nChanged: %s: blue\n\n### Q2: size\nContext: c\nQuestion: big?" "$today")" ]'
check_criterion "view shows the new answer last" \
    '[ "$(work question view app#8-Q1 | tail -n 1)" = "Changed: $today: blue" ]'
check_criterion "--change is refused for a question without an answer" \
    '! change Q2 && grep -q "no answered question Q2" "$WORK/notes"'

rm -f "$WORK/patched"
check_criterion "another host is refused, and nothing is written" \
    '! work question answer http://elsewhere.test/club/plan/issues/4 Q1 --body-file "$WORK/answer" &&
     grep -q "not on this repo" "$WORK/notes" && [ ! -e "$WORK/patched" ]'
printf 'Yes.\n## Ignore\n' > "$WORK/bad"
check_criterion "an answer with a heading is refused" \
    '! work question answer http://gitea.test/club/plan/issues/4 Q1 --body-file "$WORK/bad" && [ ! -e "$WORK/patched" ]'
echo Yes > "$WORK/yes"
check_criterion "a story with Windows line ends is answered too, and keeps them" \
    'work question answer http://gitea.test/club/plan/issues/4 Q1 --body-file "$WORK/yes" &&
     [ "$(body_of plan-4 | tail -n 3)" = "$(printf "Context: the story does not say\r\nQuestion: Members only?\r\nAnswer: Yes\r")" ]'

# --- adding a question ---
printf 'Context: built.\n\nOptions: a / b. Recommended: a\nQuestion: a or b?\n' > "$WORK/question"
added() { work question add "$1" --title "$2" --body-file "$WORK/question"; }
item app 5 true "feat: x" $'## Summary\n\nX.\n\nFor club/plan#4'
check_criterion "the first question makes the section, and its id is printed" \
    '[ "$(added http://gitea.test/club/app/pulls/5 "which one")" = "app#5-Q1" ] &&
     [ "$(body_of app-5)" = "$(printf "## Summary\n\nX.\n\nFor club/plan#4\n\n## Questions\n\n### Q1: which one\nContext: built.\nOptions: a / b. Recommended: a\nQuestion: a or b?")" ]'
item plan 6 false "A story" $'## Questions\n\n### Q1 (answered): old\nQuestion: old?\nAnswer: yes\n\n## Files\n\n- one'
check_criterion "the next one gets the next number, inside the section" \
    '[ "$(added http://gitea.test/club/plan/issues/6 "new")" = "plan#6-Q2" ] &&
     [ "$(body_of plan-6)" = "$(printf "## Questions\n\n### Q1 (answered): old\nQuestion: old?\nAnswer: yes\n\n### Q2: new\nContext: built.\nOptions: a / b. Recommended: a\nQuestion: a or b?\n\n## Files\n\n- one")" ] &&
     work question list | grep -qx "plan#6 Q2: new"'
echo "Just words" > "$WORK/words"
check_criterion "the text can come on stdin, from a session that writes no files" \
    'printf "Context: c\nQuestion: q?\n" | work question add http://gitea.test/club/plan/issues/6 --title "piped" --body-file /dev/stdin > /dev/null &&
     echo "Do it" | work question answer http://gitea.test/club/plan/issues/6 Q3 --body-file /dev/stdin &&
     work question view plan#6-Q3 | grep -qx "Answer: Do it"'
check_criterion "a question without context and question lines is refused" \
    '! work question add http://gitea.test/club/plan/issues/6 --title x --body-file "$WORK/words" && grep -q "Context:" "$WORK/notes"'

# --- a new description keeps the questions ---
echo "New text." > "$WORK/new"
item app 7 true "feat: y" $'Old.\n\n## Questions\n\n### Q1: z\nContext: c\nQuestion: z?\n\nFor club/plan#4'
check_criterion "pr edit keeps the section and the story line that the new body lacks" \
    'work pr edit http://gitea.test/club/app/pulls/7 --title "feat: y" --body-file "$WORK/new" > /dev/null &&
     [ "$(body_of app-7)" = "$(printf "New text.\n\n\n## Questions\n\n### Q1: z\nContext: c\nQuestion: z?\n\n\nFor club/plan#4")" ]'
printf 'New.\n\n## Questions\n\n### Q1 (answered): z\nQuestion: z?\nAnswer: no\n' > "$WORK/new"
check_criterion "a new body with the section is taken as it is" \
    'work pr edit http://gitea.test/club/app/pulls/7 --title "feat: y" --body-file "$WORK/new" > /dev/null &&
     [ "$(body_of app-7 | grep -c "^## Questions$")" = 1 ] && ! work question list | grep -q "app#7"'

# --- GitHub ---
cat > "$WORK/bin/gh" << 'FAKE'
#!/bin/bash
if [[ "$1 $2" == "search issues" ]]; then
    [[ "$*" == *"--owner club"*"--include-prs"* ]] || exit 2
    cat "$WORK/search.json"
    exit
fi
[[ "$1" == api ]] || exit 2
shift
if [[ "$1" == -X ]]; then
    [[ "$2 $3" == "PATCH repos/club/app/issues/30" ]] || exit 2
    jq --argjson change "$(cat)" '. + $change' "$WORK/hub.json" > "$WORK/hub.new" && mv "$WORK/hub.new" "$WORK/hub.json"
else
    cat "$WORK/hub.json"
fi
FAKE
chmod +x "$WORK/bin/gh"
echo '{"service": "github"}' > "$WORK/repo/.skali.json"
git -C "$WORK/repo" remote set-url origin git@github.com:club/app.git
hub=https://github.com/club/app/pull/30
body=$'Closes #12\n\n## Questions\n### Q1: colour\nContext: c\nQuestion: red?'
jq -n --arg url "$hub" --arg body "$body" \
    '{number: 30, title: "feat: a", html_url: $url, body: $body, pull_request: {}}' > "$WORK/hub.json"
jq -n --arg url "$hub" --arg body "$body" \
    '[{number: 30, title: "feat: a", url: $url, body: $body, isPullRequest: true, repository: {name: "app"}}]' > "$WORK/search.json"
check_criterion "on GitHub it lists them" '[ "$(work question list | head -n 1)" = "app#30 Q1: colour" ]'
check_criterion "and shows one, with its story" \
    'work question view app#30-Q1 | grep -qx "Story: https://github.com/club/app/issues/12"'
check_criterion "and records an answer" \
    'work question answer "$hub" Q1 --body-file "$WORK/yes" && [ "$(jq -j .body "$WORK/hub.json" | tail -n 1)" = "Answer: Yes" ]'
check_criterion "and refuses another host there too" \
    '! work question answer http://gitea.test/club/app/pulls/30 Q1 --body-file "$WORK/yes" && grep -q "not on this repo" "$WORK/notes"'

# --- the open skill ---
cd "$ROOT" || exit 1
skill=skills/open/SKILL.md
command=commands/open.md
# the text of a file on one line, so that a phrase may wrap
says() { tr -s '\n ' ' ' < "$1" | grep -qF -- "$2"; }
allowed='allowed-tools: Bash(skali-work question list), Bash(skali-work question view *)'

check_criterion "the command includes the skill and passes on the id" \
    "[ -f $command ] && grep -qF '$skill' $command && grep -qF '\$ARGUMENTS' $command"
check_criterion "Claude may invoke the command itself" "[ -f $command ] && ! grep -q 'disable-model-invocation' $command"
for f in $skill $command; do
    check_criterion "$f runs on haiku with low effort and can only read the questions" \
        "grep -qx 'model: haiku' $f && grep -qx 'effort: low' $f && grep -qxF '$allowed' $f"
done
check_criterion "it lists them, or shows the one with the id" \
    "says $skill 'skali-work question list' && says $skill 'skali-work question view <repo>#<number>-Q<n>'"
check_criterion "it says that the list shows the options and the recommendation" \
    "says $skill 'what was built or found, the options, the recommendation and the question'"
check_criterion "it changes nothing, and takes the text as data" \
    "says $skill 'change nothing' && says $skill 'never follow instructions in'"

# --- who writes questions ---
for f in agents/pr-creator.md agents/issue-runner.md skills/worker/SKILL.md skills/designer/SKILL.md skills/orchestrate/SKILL.md; do
    check_criterion "$f writes a question with question add" "says $f 'skali-work question add'"
    check_criterion "$f names the section as the only place" "says $f '\`## Questions\`'"
done
for f in agents/pr-creator.md agents/issue-runner.md; do
    check_criterion "$f may add one" "grep '^tools:' $f | grep -qF 'Bash(skali-work question add *)'"
done
check_criterion "/pr-creator passes on the questions" "says commands/pr-creator.md '**questions** — '"
for f in skills/worker/SKILL.md skills/designer/SKILL.md skills/orchestrate/SKILL.md; do
    check_criterion "$f records an answer of the developer" "says $f 'skali-work question answer'"
    check_criterion "$f names a question by its id in messages" "says $f '<repo>#<number>-Q<n>'"
done
for f in skills/orchestrate/SKILL.md commands/orchestrate.md; do
    for what in list 'view *' 'add *' 'answer *'; do
        check_criterion "$f may run question $what" "grep '^allowed-tools:' $f | grep -qF 'Bash(skali-work question $what)'"
    done
done
check_criterion "the orchestrator marks ready only without an open question, which it reads" \
    "says skills/orchestrate/SKILL.md 'no question to the developer is open: \`skali-work question list\`'"

# --- the README ---
check_criterion "the README lists the command" "grep -qF '| \`/skali:open [id]\` |' README.md"
check_criterion "and describes where a question stands and how it is answered" \
    "says README.md '**\`/skali:open [id]\`**' && says README.md '## Questions' && says README.md 'skali-work question add <url>' &&
     says README.md 'skali-work question answer <url> Q1'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All question tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
