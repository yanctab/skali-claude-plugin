#!/bin/bash

# Test: "skali-work story edit" and "story text", against stand-ins for the
# clients of Gitea and GitHub, which keep the story in a file. A real Gitea:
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

mkdir -p "$WORK/bin"
cat > "$WORK/bin/gt" << 'FAKE'
#!/bin/bash
[[ "$1" == --version ]] && { echo "https://gitea.com/gitea/cli/releases/tag/v1"; exit 0; }
[[ "$1" == api ]] || exit 2
shift
method=GET
[[ "$1" != -X ]] || { method="$2"; shift 2; }
path="$1"
case "$method $path" in
    "GET repos/club/plan/issues/7" | "GET repos/club/plan/issues/7?"*) cat "$WORK/story.json" ;;
    "GET repos/club/plan") echo "http://gitea.test/club/plan" ;;
    "GET repos/club/plan/issues/7/"*) echo '[[]]' ;;
    "PATCH repos/club/plan/issues/7")
        change="$(cat)"
        jq -c keys <<< "$change" >> "$WORK/changes"
        jq --argjson change "$change" '. + $change' "$WORK/story.json" > "$WORK/story.new" &&
            mv "$WORK/story.new" "$WORK/story.json" ;;
    *) echo "gt: not known: $method $path" >&2; exit 2 ;;
esac
FAKE
# the stand-in for GitHub's client
cat > "$WORK/bin/gh" << 'FAKE'
#!/bin/bash
[[ "$1 $2" != "api repos/club/plan/issues/7" ]] || { cat "$WORK/story.json"; exit; }
what="$1 $2"
shift 3
filter=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --jq) filter="$2"; shift ;;
        --body-file)
            [[ "$2" == - ]] || exit 2
            echo body >> "$WORK/changes"
            jq --rawfile body /dev/stdin '.body = $body' "$WORK/story.json" > "$WORK/story.new" &&
                mv "$WORK/story.new" "$WORK/story.json"
            shift ;;
    esac
    shift
done
case "$what" in
    "issue view") if [[ -n "$filter" ]]; then jq -r "$filter" "$WORK/story.json"; else jq -r .body "$WORK/story.json"; fi ;;
    "issue edit") ;;
    *) exit 2 ;;
esac
FAKE
chmod +x "$WORK/bin/gt" "$WORK/bin/gh"

git init -q "$WORK/repo"
git -C "$WORK/repo" remote add origin http://gitea.test/club/app.git
work() {
    (cd "$WORK/repo" && env WORK="$WORK" GITEA_CLI_CONFIG_DIR="$WORK/gt-config" \
        PATH="$WORK/bin:$PATH" "$ROOT/bin/skali-work" "$@" 2> "$WORK/notes")
}
on_gitea() {
    git -C "$WORK/repo" remote set-url origin http://gitea.test/club/app.git
    echo '{"service": "gitea"}' > "$WORK/repo/.skali.json"
}
on_github() {
    git -C "$WORK/repo" remote set-url origin git@github.com:club/app.git
    echo '{"service": "github"}' > "$WORK/repo/.skali.json"
}
story() { # <body>
    : > "$WORK/changes"
    jq -n --arg body "$1" '{number: 7, title: "A story", body: $body, state: "open",
        html_url: "http://gitea.test/club/plan/issues/7", labels: [{name: "repo/app"}],
        milestone: {id: 3, title: "Fixes"}}' > "$WORK/story.json"
}
body() { jq -j .body "$WORK/story.json"; }
unchanged() { [ ! -s "$WORK/changes" ]; }

old=$'## What to build\n\nOne.\n'
printf '## What to build\n\nTwo, with "quotes" and $HOME.\n' > "$WORK/new"

for service in gitea github; do
    "on_$service"

    story "$old"
    check_criterion "$service: story text prints the text and nothing else" \
        'work story text 7 > "$WORK/base" && cmp -s "$WORK/base" <(printf "%s" "$old")'
    check_criterion "$service: story edit replaces the text, and story view shows it" \
        'work story edit 7 --body-file "$WORK/new" --base-file "$WORK/base" && cmp -s <(body) "$WORK/new" &&
         work story view 7 | grep -qF "Two, with \"quotes\""'

    story "$old"
    work story text 7 > "$WORK/base"
    story "$old"$'Added by someone else.\n'
    check_criterion "$service: an edit is refused, changing nothing, when the text changed since it was read" \
        '! work story edit 7 --body-file "$WORK/new" --base-file "$WORK/base" && grep -q "changed since" "$WORK/notes" &&
         unchanged && [[ "$(body)" == *"someone else."* ]]'
    check_criterion "$service: the whole text is refused without what was read" \
        '! work story edit 7 --body-file "$WORK/new" && grep -q -- "--base-file" "$WORK/notes" && unchanged'
    story $'## What to build\r\n\r\nOne.\r\n'
    check_criterion "$service: other line endings are no change" \
        'work story edit 7 --body-file "$WORK/new" --base-file <(printf "%s" "$old") && cmp -s <(body) "$WORK/new"'

    answered=$'## What to build\n\nOne.\n\n## Questions\n\n### Q1 (answered): Which\nContext: built.\nQuestion: a or b?\nAnswer: Take a.\n'
    story "$answered"
    check_criterion "$service: an answer is changed with --old and --new, and question view shows it" \
        'work story edit 7 --old "Answer: Take a." --new "Answer: Take b, not \"a\"." &&
         cmp -s <(body) <(printf "%s" "${answered/Take a./Take b, not \"a\".}") &&
         work question view plan#7-Q1 | grep -qx "Answer: Take b, not \"a\"."'
    story $'One.\nOne.\n'
    check_criterion "$service: a replace is refused unless --old occurs exactly once" \
        '! work story edit 7 --old One. --new Two. && grep -q "2 times" "$WORK/notes" && unchanged &&
         ! work story edit 7 --old Three. --new Two. && grep -q "0 times" "$WORK/notes" && unchanged'
    story $'One.\r\nTwo.\r\n'
    from=$'One.\nTwo.' to=$'Three.\nFour.'
    check_criterion "$service: a replace over two lines keeps the line endings" \
        'work story edit 7 --old "$from" --new "$to" && cmp -s <(body) <(printf "Three.\r\nFour.\r\n")'
    story "$old"
    printf '%s' "$old" > "$WORK/base"
    story "$old"$'More.\n'
    check_criterion "$service: a replace with what was read is refused after a change" \
        '! work story edit 7 --old One. --new Two. --base-file "$WORK/base" && grep -q "changed since" "$WORK/notes" && unchanged'
    story "$old"
    check_criterion "$service: an edit that would leave no text is refused" \
        '! work story edit 7 --old "$old" --new "" && grep -q "empty" "$WORK/notes" && unchanged'

    story "$old"
    cp "$WORK/story.json" "$WORK/before.json"
    check_criterion "$service: only the text is written, and title, feature and labels stay" \
        'work story edit 7 --old One. --new Two. && [ "$(wc -l < "$WORK/changes")" -eq 1 ] &&
         cmp -s <(jq -S "del(.body)" "$WORK/story.json") <(jq -S "del(.body)" "$WORK/before.json")'
done
check_criterion "gitea: the change holds the text alone, so the board column stays too" \
    'on_gitea && story "$old" && work story edit 7 --old One. --new Two. && [ "$(cat "$WORK/changes")" = "[\"body\"]" ]'

# on GitHub the text also says the feature
on_github
sliced=$'## Parent\n\n#3\n\n## What to build\n\nOne.\n'
for change in "#3 #4" "Parent Part"; do
    read -r from to <<< "$change"
    story "$sliced"
    check_criterion "github: an edit that changes the feature ($from to $to) is refused" \
        '! work story edit 7 --old "$from" --new "$to" && grep -q "story feature" "$WORK/notes" && unchanged'
done
story "$sliced"
check_criterion "github: one that keeps the feature is made" \
    'work story edit 7 --old One. --new Two. && [[ "$(body)" == *Two.* ]]'
story "$old"
check_criterion "github: an edit that gives a story a feature is refused" \
    '! work story edit 7 --old One. --new $'\''One.\n\n## Parent\n\n#4'\'' && grep -q "story feature" "$WORK/notes" && unchanged'

# --- what says to use it ---
cd "$ROOT" || exit 1
# the text of a file on one line, so that a phrase may wrap
says() { tr -s '\n ' ' ' < "$1" | grep -qF -- "$2"; }
check_criterion "the README lists story text and story edit" \
    "says README.md 'skali-work story text <ref>' && says README.md 'skali-work story edit <ref> --body-file <f> --base-file <f>' &&
     says README.md '--old <text> --new <text>'"
check_criterion "the worker skill says to change a story's text with it, not with gt or a comment" \
    "says skills/worker/SKILL.md 'skali-work story edit <ref>' && says skills/worker/SKILL.md 'never with \`gt\`, and not with a comment'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All story edit tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
