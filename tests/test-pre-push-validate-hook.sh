#!/bin/bash

# Test suite for hooks/pre-push-lint-validate.sh
# The hook validates a plugin repo before a push. In any other repo (skali
# itself, a variant repo) it must let the push through untouched.

HOOK="$(pwd)/hooks/pre-push-lint-validate.sh"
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

# fake claude: fails validation when FAKE_VALIDATE_EXIT is non-zero
mkdir -p "$WORK/bin"
cat > "$WORK/bin/claude" << 'FAKE'
#!/bin/bash
echo "$*" >> "$FAKE_CALLS"
echo "validate says: broken frontmatter in commands/x.md"
exit "${FAKE_VALIDATE_EXIT:-0}"
FAKE
chmod +x "$WORK/bin/claude"
export FAKE_CALLS="$WORK/calls"

mkrepo() {
    mkdir -p "$1" && git -C "$1" init -q
}
mkrepo "$WORK/variant"
mkrepo "$WORK/plugin"
mkdir -p "$WORK/plugin/.claude-plugin" && echo '{}' > "$WORK/plugin/.claude-plugin/plugin.json"

# run <repo> <validate exit> <command> -> sets CODE, ERR, CALLS
run() {
    : > "$FAKE_CALLS"
    (cd "$1" && jq -n --arg c "$3" '{tool_input:{command:$c}}' |
        FAKE_VALIDATE_EXIT="$2" PATH="$WORK/bin:$PATH" bash "$HOOK" > /dev/null 2> "$WORK/err")
    CODE=$?
    ERR="$(cat "$WORK/err")"
    CALLS="$(cat "$FAKE_CALLS")"
}

run "$WORK/variant" 1 "git push origin feat/x"
check_criterion 'push in a non-plugin repo is allowed' "[ $CODE -eq 0 ]"
check_criterion 'push in a non-plugin repo does not run claude plugin validate' '[ -z "$CALLS" ]'

run "$WORK/plugin" 0 "git push origin feat/x"
check_criterion 'push in a plugin repo that validates is allowed' "[ $CODE -eq 0 ]"
check_criterion 'push in a plugin repo runs claude plugin validate' 'grep -q "plugin validate" <<< "$CALLS"'

run "$WORK/plugin" 1 "git push origin feat/x"
check_criterion 'push in a plugin repo that fails validation is refused with exit 2' "[ $CODE -eq 2 ]"
check_criterion 'the validation output is on stderr' 'grep -q "broken frontmatter" <<< "$ERR"'

run "$WORK/plugin" 1 "git status"
check_criterion 'a command that is not a push is never gated' "[ $CODE -eq 0 ] && [ -z \"\$CALLS\" ]"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All pre-push validate hook tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
