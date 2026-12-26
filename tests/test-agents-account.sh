#!/bin/bash

# Test suite for the agents' GitHub account: hooks/agents-account.sh (the
# SessionStart hook), bin/skali-agents-account (the check) and
# bin/skali-maintainer (the setting).
# Every run has a home of its own and a stand-in for gh; git is the real one.

ROOT="$(pwd)"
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

# The stand-in: its login is the one in $GH_CONFIG_DIR/hosts.yml, else
# $OWN_LOGIN, the login of the machine. FAKE_API_FAILS stands for a removed
# token or no network.
mkdir -p "$WORK/bin"
cat > "$WORK/bin/gh" << 'FAKE'
#!/bin/bash
hosts="${GH_CONFIG_DIR:-/nonexistent}/hosts.yml"
if [[ -r "$hosts" ]]; then
    login="$(sed -n 's/^ *user: *//p' "$hosts")"
    token="$(sed -n 's/^ *oauth_token: *//p' "$hosts" | head -n 1)"
else
    login="${OWN_LOGIN:-}"
    token="own-secret"
fi
case "$1 $2" in
    "api user")
        [[ -z "${FAKE_API_FAILS:-}" && -n "$login" ]] || { echo "HTTP 401 $token" >&2; exit 1; }
        echo "4242 $login" ;;
    "auth git-credential")
        [[ "$3" == get ]] && printf 'username=%s\npassword=%s\n' "$login" "$token" ;;
esac
FAKE
chmod +x "$WORK/bin/gh"

TOKEN="agents-secret-token"

# new_home [agents' login] [maintainer]: a fresh home. The machine's own git
# config has a credential helper with the maintainer's password.
new_home() {
    H="$(mktemp -d "$WORK/home.XXXXXX")"
    printf '[user]\n\tname = Own Name\n\temail = own@example.org\n[credential]\n\thelper = "!f() { echo username=own; echo password=own-secret; }; f"\n' > "$H/.gitconfig"
    mkdir -p "$H/.config/skali-agents/gh"
    if [[ -n "${1:-}" ]]; then
        printf 'github.com:\n    users:\n        %s:\n            oauth_token: %s\n    oauth_token: %s\n    user: %s\n' \
            "$1" "$TOKEN" "$TOKEN" "$1" > "$H/.config/skali-agents/gh/hosts.yml"
    fi
    if [[ -n "${2:-}" ]]; then
        printf '%s\n' "$2" > "$H/.config/skali-agents/maintainer"
    fi
    ENV_FILE="$H/env.sh"
    : > "$ENV_FILE"
    git init -q "$H/repo"
    git -C "$H/repo" remote add origin git@github.com:club/app.git
}

# isolated <command...>: run it with nothing of this machine's environment
isolated() {
    env -i HOME="$H" PATH="$WORK/bin:$PATH" GIT_CONFIG_NOSYSTEM=1 \
        OWN_LOGIN="${OWN_LOGIN:-}" FAKE_API_FAILS="${FAKE_API_FAILS:-}" "$@"
}

# run_hook -> sets OUT (stdout and stderr) and CODE
run_hook() {
    OUT="$(echo '{"source":"startup"}' | isolated CLAUDE_ENV_FILE="$ENV_FILE" bash "$ROOT/hooks/agents-account.sh" 2>&1)"
    CODE=$?
}

# in_session <command>: run it as a Bash command of the session would be
in_session() {
    isolated GH_TOKEN=own-secret bash -c "source '$ENV_FILE'; cd '$H/repo'; $1" 2>&1
}

fill='printf "protocol=https\nhost=github.com\n\n" | git credential fill'

# --- the session uses the agents' login ---
new_home club-bot the-maintainer
run_hook
check_criterion 'hook: exit 0' "[ $CODE -eq 0 ]"
check_criterion 'gh reads the configuration of the agents' \
    '[ "$(in_session "echo \$GH_CONFIG_DIR")" = "$H/.config/skali-agents/gh" ]'
check_criterion 'a token of the machine in the environment is dropped' \
    '[ -z "$(in_session "echo \$GH_TOKEN\$GITHUB_TOKEN")" ]'
for url in git@github.com:club/app.git ssh://git@github.com/club/app.git ssh://git@ssh.github.com:443/club/app.git; do
    git -C "$H/repo" remote set-url origin "$url"
    check_criterion "git push goes over HTTPS for $url" \
        '[ "$(in_session "git remote get-url --push origin")" = https://github.com/club/app.git ]'
done
check_criterion "git asks gh for the agents' login, not the machine's helper" \
    'in_session "$fill" | grep -qx "password=$TOKEN"'
check_criterion "commits carry the agents' name" \
    '[ "$(in_session "git commit -q --allow-empty -m x && git log -1 --format=%an/%ae/%cn/%ce")" = "club-bot/4242+club-bot@users.noreply.github.com/club-bot/4242+club-bot@users.noreply.github.com" ]'
check_criterion 'the token is neither printed nor written to the environment file' \
    '! grep -q "$TOKEN" <<< "$OUT" && ! grep -q "$TOKEN" "$ENV_FILE"'
check_criterion "the agents' account is accepted: no warning to the developer" \
    '! grep -q systemMessage <<< "$OUT" && grep -q club-bot <<< "$OUT"'

cp "$ENV_FILE" "$H/first.sh"
run_hook
check_criterion 'a second start (resume) sets the same values' \
    'cmp -s <(cat "$H/first.sh" "$H/first.sh") "$ENV_FILE"'

# --- the check ---
# run_check -> sets OUT and CODE
run_check() {
    OUT="$(isolated bash "$ROOT/bin/skali-agents-account" 2>&1)"
    CODE=$?
}

new_home club-bot the-maintainer
run_check
check_criterion "check: accepts the agents' account" "[ $CODE -eq 0 ]"

new_home The-Maintainer the-maintainer
run_check
check_criterion "check: warns when the stored login is the maintainer's" \
    "[ $CODE -eq 1 ] && grep -qi \"maintainer's account\" <<< \"\$OUT\""

new_home "" the-maintainer
OWN_LOGIN=the-maintainer run_check
check_criterion "check: warns when the machine's login is the maintainer's" \
    "[ $CODE -eq 1 ] && grep -qi \"maintainer's account\" <<< \"\$OUT\""

new_home club-bot the-maintainer
FAKE_API_FAILS=1 run_check
check_criterion 'check: a login that GitHub refuses is not accepted, and nothing of it is printed' \
    "[ $CODE -eq 2 ] && ! grep -q '$TOKEN' <<< \"\$OUT\""

# --- nothing set up, or half: the session starts and is told ---
new_home "" ""
OWN_LOGIN=the-maintainer run_hook
check_criterion 'nothing set up: exit 0' "[ $CODE -eq 0 ]"
check_criterion 'nothing set up: the session is left as it is' '[ ! -s "$ENV_FILE" ]'
check_criterion 'nothing set up: the developer is told what to set up and where to read' \
    'jq -r .systemMessage <<< "$OUT" | grep -q "not stored" && jq -r .systemMessage <<< "$OUT" | grep -q "maintainer" && grep -q README <<< "$OUT"'

new_home club-bot ""
run_hook
check_criterion 'no maintainer name: the agents login is used and the name is asked for' \
    "[ $CODE -eq 0 ] && [ -s \"\$ENV_FILE\" ] && jq -r .systemMessage <<< \"\$OUT\" | grep -q 'name is not set'"

new_home club-bot the-maintainer
FAKE_API_FAILS=1 run_hook
check_criterion "GitHub refuses the login: still the agents' configuration and name, never the machine's" \
    "[ $CODE -eq 0 ] && in_session \"\$fill\" | grep -qx \"password=\$TOKEN\" && [ \"\$(in_session 'echo \$GIT_AUTHOR_NAME')\" = club-bot ]"

new_home club-bot the-maintainer
OUT="$(echo '{}' | isolated bash "$ROOT/hooks/agents-account.sh" 2>&1)"
CODE=$?
check_criterion 'no CLAUDE_ENV_FILE: exit 0 and says the session is not switched' \
    "[ $CODE -eq 0 ] && grep -q 'could not be switched' <<< \"\$OUT\""

# only bash: no gh, jq, grep or sed to be found
mkdir -p "$WORK/bare"
ln -s "$(command -v bash)" "$WORK/bare/bash"
new_home "" the-maintainer
echo '{}' | env -i HOME="$H" PATH="$WORK/bare" CLAUDE_ENV_FILE="$ENV_FILE" "$WORK/bare/bash" "$ROOT/hooks/agents-account.sh" > /dev/null 2>&1
CODE=$?
check_criterion 'tools missing: exit 0' "[ $CODE -eq 0 ]"

check_criterion 'hooks.json runs it at session start, with a time limit' \
    "jq -e '.hooks.SessionStart[0].hooks[0] | (.command | endswith(\"/hooks/agents-account.sh\")) and .timeout <= 30' hooks/hooks.json > /dev/null"

# --- just setup runs the same check ---
new_home "" the-maintainer
for t in just claude jq; do
    [[ -e "$WORK/bin/$t" ]] || printf '#!/bin/bash\nexit 0\n' > "$WORK/bin/$t"
    chmod +x "$WORK/bin/$t"
done
OUT="$(OWN_LOGIN=the-maintainer isolated bash "$ROOT/scripts/setup.sh" 2>&1)"
CODE=$?
rm "$WORK/bin/just" "$WORK/bin/claude" "$WORK/bin/jq"
check_criterion "setup warns for the maintainer's account and still succeeds" \
    "[ $CODE -eq 0 ] && grep -qi \"maintainer's account\" <<< \"\$OUT\""

# --- who new issues are assigned to ---
new_home "" the-maintainer
check_criterion 'skali-maintainer prints the name set' \
    '[ "$(isolated bash "$ROOT/bin/skali-maintainer")" = the-maintainer ]'
printf '@the-maintainer\r\n' > "$H/.config/skali-agents/maintainer"
check_criterion 'a name written with @ is the same name' \
    '[ "$(isolated bash "$ROOT/bin/skali-maintainer")" = the-maintainer ]'
printf 'a name; rm -rf x\n' > "$H/.config/skali-agents/maintainer"
check_criterion 'what cannot be a GitHub name counts as not set' \
    '[ -z "$(isolated bash "$ROOT/bin/skali-maintainer")" ]'
new_home "" ""
check_criterion 'without the setting skali-maintainer prints nothing and succeeds' \
    'out="$(isolated bash "$ROOT/bin/skali-maintainer" 2>&1)" && [ -z "$out" ]'

check_criterion 'no skill, command or agent assigns to @me' \
    '! grep -rn "@me" agents skills commands'
for f in agents/issue-slicer.md agents/prd-researcher.md agents/tile-researcher.md \
    skills/new-prd/SKILL.md skills/new-tile/SKILL.md; do
    check_criterion "$f assigns to the maintainer, and says when the issue is unassigned" \
        "grep -q 'skali-maintainer' $f && grep -q -- '--assignee <name>' $f && grep -q 'unassigned' $f"
done
for f in agents/issue-slicer.md agents/prd-researcher.md agents/tile-researcher.md; do
    check_criterion "$f may run skali-maintainer" \
        "grep -q '^tools:.*Bash(skali-maintainer)' $f"
done
check_criterion 'prd-to-issues passes the note about unassigned issues on' \
    "grep -q 'unassigned' skills/prd-to-issues/SKILL.md"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All agents' account tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
