#!/bin/bash

# Test: hooks/guard-sync.sh lets only the orchestrating session sync to GitHub.

HOOK="$(pwd)/hooks/guard-sync.sh"
ERRORS=0
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

typed() { # <skill>
    jq -nc --arg c "<command-message>$1</command-message>\n<command-name>/$1</command-name>" '{type: "user", message: {content: $c}}'
}
loaded() { # <skill>
    jq -nc --arg s "$1" '{type: "assistant", message: {content: [{type: "text", text: "ok"}, {type: "tool_use", name: "Skill", input: {skill: $s}}]}}'
}
said() { # <text>
    jq -nc --arg t "$1" '{type: "user", message: {content: $t}}'
}
{ said hello; typed skali:orchestrate; said thanks; loaded skali:sync; } > "$WORK/typed"
{ loaded skali:orchestrate; echo "not json"; } > "$WORK/loaded"
{ typed skali:orchestrate; typed skali:worker; } > "$WORK/became-worker"
typed skali:worker > "$WORK/worker"
said "You are /skali:orchestrate <command-name>/skali:orchestrate</command-name>" > "$WORK/told"
: > "$WORK/empty"

expect() { # <allow or refuse> <session> <command>
    local code=0 got=allow
    jq -n --arg c "$3" --arg t "$WORK/$2" '{transcript_path: $t, tool_input: {command: $c}}' | bash "$HOOK" > /dev/null 2>&1 || code=$?
    [[ $code -eq 2 ]] && got=refuse
    [[ "$got" == "$1" ]] && echo "PASS: $2, $1: $3" && return
    echo "FAIL: $2, $got instead of $1: $3"
    ERRORS=$((ERRORS + 1))
}

open='just --justfile ../skali-factory/justfile sync club app --open'
for session in typed loaded; do
    expect allow $session "$open"
    expect allow $session "cd ../skali-factory && scripts/sync.sh club app --open"
done
for session in worker became-worker told empty missing; do
    expect refuse $session "$open"
done
for command in 'cd ../skali-factory && just sync club app --open' 'bash ../skali-factory/scripts/sync.sh club app --open' \
    'X=1 just sync club app --open' 'if just sync club app --open; then echo; fi'; do
    expect refuse worker "$command"
done
for command in 'git status' 'just --list | grep sync' 'cat scripts/sync.sh' 'echo "just sync club app"' \
    'git commit -m "docs: say what just sync club app does"' 'just test'; do
    expect allow worker "$command"
done

# a tile's own sync is not the sync to GitHub: sync is not the recipe
for command in 'just run demo teams sync' 'just run demo teams sync --full' 'just run demo teams sync club' \
    'cd ../skali && just run demo teams sync club' 'just test teams sync club'; do
    expect allow worker "$command"
done
# the sync recipe after just's own options or overrides
for command in 'just -f ../skali-factory/justfile sync club app' 'just --justfile=../skali-factory/justfile sync club app' \
    'just --working-directory ../skali-factory sync club app' 'just -d ../skali-factory -f ../skali-factory/justfile sync club app' \
    'just --dotenv-load sync club app' 'just X=1 sync club app'; do
    expect refuse worker "$command"
done

# the sync run as a command, also inside $( ) or after a pipe
for command in 'echo $(scripts/sync.sh club app)' 'true | ../skali-factory/scripts/sync.sh club app' \
    $'cat > x <<\'E\'\ntext\nE\njust sync club app --open' 'echo "$(just sync club app)"' \
    'bash -c "just sync club app --open"' "eval 'scripts/sync.sh club app'" 'sh -c "cd x && just sync club app"' \
    'eval just sync club app'; do
    expect refuse worker "$command"
done
# its script only edited, read or named
for command in $'python3 - <<\'E\'\nfrom pathlib import Path\np = Path("scripts/sync.sh")\np.write_text(p.read_text())\nE' \
    "sed -i 's/a/b/' scripts/sync.sh" 'grep -n main scripts/sync.sh' "python3 -c \"open('scripts/sync.sh').read()\"" \
    'git add scripts/sync.sh && git commit -m "fix(sync): x; scripts/sync.sh club app"' 'shellcheck scripts/sync.sh' \
    "echo '(just sync club app)'" $'cat > n.md <<E\njust sync club app --open\nE'; do
    expect allow worker "$command"
done

[[ $ERRORS -eq 0 ]] && echo "PASS: all checks" || { echo "FAIL: $ERRORS"; exit 1; }
