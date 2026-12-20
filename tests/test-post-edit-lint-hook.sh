#!/bin/bash

# Test suite for hooks/post-edit-lint.sh
# Runs the hook against a fake `just` on PATH and checks what Claude would
# see: nothing on success, the lint output on stderr with exit code 2 on
# failure. (The make-based hook this replaces was silent on failure.)

HOOK="$(pwd)/hooks/post-edit-lint.sh"
ERRORS=0
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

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

# A fake just: FAKE_RECIPES is what `just --summary` prints (unset = no
# justfile found), FAKE_LINT_EXIT is the exit code of lint recipes. Every
# call is appended to $WORK/calls.
mkdir -p "$WORK/bin" "$WORK/empty"
cat > "$WORK/bin/just" << 'FAKE'
#!/bin/bash
echo "$*" >> "$FAKE_CALLS"
if [[ "$1" == "--summary" ]]; then
    [[ -n "${FAKE_RECIPES:-}" ]] || { echo "error: No justfile found" >&2; exit 1; }
    echo "$FAKE_RECIPES"
    exit 0
fi
echo "lint output for: $*"
echo "src/x.rs:3: something is wrong"
exit "${FAKE_LINT_EXIT:-0}"
FAKE
chmod +x "$WORK/bin/just"
export FAKE_CALLS="$WORK/calls"

PAYLOAD='{"tool_name":"Edit","tool_input":{"file_path":"tiles/demo/backend/src/lib.rs"}}'

# run <recipes> <lint exit> [payload] -> sets OUT, ERR, CODE, CALLS
run() {
    : > "$FAKE_CALLS"
    OUT="$(printf '%s' "${3-$PAYLOAD}" | FAKE_RECIPES="$1" FAKE_LINT_EXIT="$2" PATH="$WORK/bin:$PATH" bash "$HOOK" 2> "$WORK/err")"
    CODE=$?
    ERR="$(cat "$WORK/err")"
    CALLS="$(cat "$FAKE_CALLS")"
}

run "build lint test" 0
check_criterion 'lint passes: exit 0' "[ $CODE -eq 0 ]"
check_criterion 'lint passes: nothing on stdout or stderr' '[ -z "$OUT" ] && [ -z "$ERR" ]'
check_criterion 'without a lint-file recipe it runs `just lint`' 'grep -qx "lint" <<< "$CALLS"'

run "build lint test" 1
check_criterion 'lint fails: exit code is 2' "[ $CODE -eq 2 ]"
check_criterion 'lint fails: the lint output is on stderr' 'grep -q "something is wrong" <<< "$ERR"'
check_criterion 'lint fails: nothing on stdout' '[ -z "$OUT" ]'

run "build lint lint-file test" 1
check_criterion 'with a lint-file recipe it lints only the edited file' \
    'grep -qx "lint-file tiles/demo/backend/src/lib.rs" <<< "$CALLS" && ! grep -qx "lint" <<< "$CALLS"'
check_criterion 'lint-file failure: exit 2 with output on stderr' \
    "[ $CODE -eq 2 ] && grep -q 'something is wrong' <<< \"\$ERR\""

run "build lint lint-file test" 0 '{"tool_name":"Edit","tool_input":{}}'
check_criterion 'no file path in the payload: falls back to `just lint`' 'grep -qx "lint" <<< "$CALLS"'

run "build lint-files test" 1
check_criterion 'a recipe that only resembles lint is not run' \
    "[ $CODE -eq 0 ] && [ \"\$CALLS\" = '--summary' ]"

run "" 1
check_criterion 'no justfile: exit 0 and silent' "[ $CODE -eq 0 ] && [ -z \"\$OUT\$ERR\" ]"

: > "$FAKE_CALLS"
printf '%s' "$PAYLOAD" | PATH="$WORK/empty:/usr/bin:/bin" bash "$HOOK" > /dev/null 2>&1
CODE=$?
if PATH="$WORK/empty:/usr/bin:/bin" command -v just > /dev/null 2>&1; then
    echo "SKIP: a system-wide just is installed; cannot test its absence"
else
    check_criterion 'no just binary: exit 0' "[ $CODE -eq 0 ]"
fi

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All post-edit-lint hook tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
