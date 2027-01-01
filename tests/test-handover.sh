#!/bin/bash

# Test suite for "skali-work handover". It keeps the handover in a temporary
# folder: it never touches the developer's own.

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

git init -q "$WORK/repo"
git -C "$WORK/repo" remote add origin http://gitea.test/club/app.git
echo '{"service": "gitea"}' > "$WORK/repo/.skali.json"

export XDG_DATA_HOME="$WORK/data"
handover="$WORK/data/skali/handover.md"
work() { (cd "$WORK/repo" && "$ROOT/bin/skali-work" "$@" 2> "$WORK/notes"); }

check_criterion "view says when there is no handover" \
    '[ "$(work handover view)" = "No handover." ]'

printf 'first day\n' > "$WORK/body"
work handover set --body-file "$WORK/body" > /dev/null
check_criterion "set writes handover.md in the skali data folder" \
    '[ "$(cat "$handover" 2> /dev/null)" = "first day" ]'
check_criterion "view prints it" '[ "$(work handover view)" = "first day" ]'

printf 'second day\n' | work handover set --body-file /dev/stdin > /dev/null
check_criterion "set replaces it, also from standard input" \
    '[ "$(work handover view)" = "second day" ]'

refused() { # <skali-work arguments>...: a usage or input error, and the handover stays
    local code=0
    work "$@" < /dev/null > /dev/null || code=$?
    [[ $code -eq 2 && "$(cat "$handover" 2> /dev/null)" == "second day" ]]
}
printf ' \n\n' > "$WORK/blank"
check_criterion "set refuses an empty body" 'refused handover set --body-file "$WORK/blank"'
check_criterion "and a file that is not there" 'refused handover set --body-file "$WORK/none"'
check_criterion "and a call without --body-file" 'refused handover set "$WORK/body"'

check_criterion "the README describes both commands" \
    'grep -q "skali-work handover set --body-file" "$ROOT/README.md" &&
     grep -q "skali-work handover view" "$ROOT/README.md" && grep -q "handover\.md" "$ROOT/README.md"'

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All handover tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
