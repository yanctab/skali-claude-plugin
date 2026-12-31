#!/bin/bash

# Test: "skali-work story feature", which sets the feature of a story that is
# there, against stand-ins for the clients of Gitea and GitHub. A real Gitea:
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
# the plan has the features F3 and F4, and the story 7
cat > "$WORK/bin/gt" << 'FAKE'
#!/bin/bash
[[ "$1" == --version ]] && { echo "https://gitea.com/gitea/cli/releases/tag/v1"; exit 0; }
[[ "$1" == api ]] || exit 2
shift
method=GET
[[ "$1" != -X ]] || { method="$2"; shift 2; }
path="$1"
case "$method $path" in
    "GET repos/club/plan/milestones/"*) cat "$WORK/F${path##*/}.json" 2> /dev/null || { echo "gt: 404 $path" >&2; exit 1; } ;;
    "GET repos/club/plan/issues/7") cat "$WORK/story.json" ;;
    "GET repos/club/plan/issues/7/"*) echo '[[]]' ;;
    "PATCH repos/club/plan/issues/7")
        change="$(cat)"
        echo "$change" >> "$WORK/changes"
        milestone="$WORK/F$(jq .milestone <<< "$change").json"
        jq --slurpfile m "$milestone" '.milestone = $m[0]' "$WORK/story.json" > "$WORK/story.new" &&
            mv "$WORK/story.new" "$WORK/story.json" ;;
    *) echo "gt: not known: $method $path" >&2; exit 2 ;;
esac
FAKE
chmod +x "$WORK/bin/gt"
echo '{"id": 3, "title": "Fixes"}' > "$WORK/F3.json"
echo '{"id": 4, "title": "Search"}' > "$WORK/F4.json"

git init -q "$WORK/repo"
git -C "$WORK/repo" remote add origin http://gitea.test/club/app.git
echo '{"service": "gitea"}' > "$WORK/repo/.skali.json"
work() {
    (cd "$WORK/repo" && env WORK="$WORK" GITEA_CLI_CONFIG_DIR="$WORK/gt-config" \
        PATH="$WORK/bin:$PATH" "$ROOT/bin/skali-work" "$@" 2> "$WORK/notes")
}
reset_story() {
    : > "$WORK/changes"
    jq -n --slurpfile m "$WORK/F3.json" '{number: 7, title: "A story", body: "The text.", state: "open",
        html_url: "http://gitea.test/club/plan/issues/7", labels: [], milestone: $m[0]}' > "$WORK/story.json"
}

# --- Gitea ---
reset_story
check_criterion "on Gitea the feature is given as F<n>, and story view shows the new one" \
    'work story feature 7 F4 && work story view 7 | grep -qx "feature:	F4 Search"'
reset_story
check_criterion "or as the URL of the feature, with the story as its URL" \
    'work story feature http://gitea.test/club/plan/issues/7 http://gitea.test/club/plan/milestone/4 &&
     work story view 7 | grep -qx "feature:	F4 Search"'
refused() { # <words of the reason> <story> <feature>: and nothing was changed
    local words="$1"
    shift
    ! work story feature "$@" && grep -q "$words" "$WORK/notes" && [ ! -s "$WORK/changes" ]
}
reset_story
check_criterion "a feature that the plan has not is refused, and the story stays" \
    'refused "there is no feature F9" 7 F9'
# as an unknown feature: in our words, with exit 3, and nothing changed
unknown_story() { # <words of the reason> <story> <feature>
    local status=0
    work story feature "$2" "$3" || status=$?
    [ "$status" -eq 3 ] && grep -qx "skali-work: $1 Nothing was done." "$WORK/notes" && [ ! -s "$WORK/changes" ]
}
reset_story
check_criterion "a story that the plan has not is refused like an unknown feature" \
    'unknown_story "there is no story #99 in club/plan, or it cannot be read." 99 F4'

# --- GitHub ---
# the PRDs are #10 and #12, and the story is #11
cat > "$WORK/bin/gh" << 'FAKE'
#!/bin/bash
what="$1 $2" number="${3##*/}"
shift 3
while [[ $# -gt 0 ]]; do
    case "$1" in
        --jq) filter="$2"; shift ;;
        --body-file)
            echo "$number" >> "$WORK/changes"
            if [[ "$2" == - ]]; then cat; else cat "$2"; fi > "$WORK/new-body"
            jq --rawfile body "$WORK/new-body" '.body = $body' "$WORK/issue-$number.json" > "$WORK/issue.new" &&
                mv "$WORK/issue.new" "$WORK/issue-$number.json"
            shift ;;
    esac
    shift
done
[[ -f "$WORK/issue-$number.json" ]] || { echo "gh: Could not resolve to an Issue" >&2; exit 1; }
case "$what" in
    "issue view") jq -r "${filter:-.body}" "$WORK/issue-$number.json" ;;
    "issue edit") ;;
    *) exit 2 ;;
esac
FAKE
chmod +x "$WORK/bin/gh"
git -C "$WORK/repo" remote set-url origin git@github.com:club/app.git
echo '{"service": "github"}' > "$WORK/repo/.skali.json"
echo '{"title": "PRD: Borrow a book", "body": "The PRD."}' > "$WORK/issue-10.json"
echo '{"title": "PRD: Smaller fixes", "body": "The PRD."}' > "$WORK/issue-12.json"
issue() { # <body of the story>
    : > "$WORK/changes"
    jq -n --arg body "$1" '{title: "A story", body: $body}' > "$WORK/issue-11.json"
}
body_is() { # <body>: the story has exactly this text
    cmp -s <(jq -j .body "$WORK/issue-11.json") <(printf '%s' "$1")
}

old=$'## Parent\r\n\r\n#10 (the PRD)\r\n\r\nSee #10.\r\n\r\n## Blocked by\r\n\r\n- Blocked by #10\r\n'
issue "$old"
check_criterion "on GitHub the story names the new PRD, and story view shows it" \
    'work story feature 11 12 && work story view 11 | grep -q "^#12 (the PRD)"'
check_criterion "and nothing else of the text changes" 'body_is "${old/\#10 (/\#12 (}"'
issue "$old"
check_criterion "the PRD and the story can be given as URLs" \
    'work story feature https://github.com/club/app/issues/11 https://github.com/club/app/issues/12 &&
     body_is "${old/\#10 (/\#12 (}"'
issue $'The text.\n'
new=$'## Parent\n\n#12\n\nThe text.\n'
check_criterion "a story without a PRD gets the section that names it" \
    'work story feature 11 12 && body_is "$new"'
issue "$old"
check_criterion "on GitHub an issue that is not there is refused as a feature" 'refused "there is no feature #99" 11 99'
echo '{"title": "Search", "body": "A story."}' > "$WORK/issue-13.json"
issue "$old"
check_criterion "on GitHub an unknown story is refused like an unknown feature" \
    'unknown_story "there is no story #99 in club/app, or it cannot be read." 99 12'
check_criterion "and given as its URL" \
    'unknown_story "there is no story #99 in club/app, or it cannot be read." https://github.com/club/app/issues/99 12'
check_criterion "and F<n>, which GitHub does not have" 'refused "not a feature: F12" 11 F12'
check_criterion "and one that is no PRD" 'refused "#13 is not a feature" 11 13'
check_criterion "and a feature or a story of another repo" \
    'refused "is not in club/app" 11 https://github.com/club/other/issues/12 &&
     refused "is not in club/app" https://github.com/club/other/issues/11 12'
issue $'## Parent\n\nThe search.\n'
check_criterion "a section that names no PRD by its number is not guessed at" 'refused "names no PRD by its number" 11 12'

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All story feature tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
