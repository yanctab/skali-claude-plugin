#!/bin/bash

# Test: lint refuses a pipe into grep -q. It lints a copy of the repo, so that
# the real files are not touched.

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

lint_with() { # <file in the copy> <line>...
    local file="$1"
    shift
    rm -rf "$WORK/repo"
    mkdir -p "$WORK/repo/.claude"
    cp -r "$ROOT"/{.claude-plugin,.skali.json,bin,hooks,scripts,tests} "$WORK/repo/"
    cp "$ROOT/.claude/settings.json" "$WORK/repo/.claude/"
    printf '%s\n' '#!/usr/bin/env bash' "$@" > "$WORK/repo/$file"
    chmod +x "$WORK/repo/$file"
    bash "$WORK/repo/scripts/lint.sh" > "$WORK/output" 2>&1
}
refused() { # <file> <line>...
    ! lint_with "$@" && grep -q "FAIL pipe into grep -q" "$WORK/output" && grep -qF "$1:" "$WORK/output"
}

check_criterion "a pipe into grep -q in a program is refused" \
    "refused bin/probe 'gt --version | grep -q x'"
check_criterion "and in a hook in a subfolder, with another flag before -q" \
    "refused hooks/lib/probe.sh 'gt --version | grep -E -qx x'"
check_criterion "and in a script, when grep starts the next line" \
    "refused scripts/probe.sh 'gt --version |' '    grep -qE x'"
check_criterion "a comment, a here-string and || are allowed" \
    "lint_with bin/probe '# a | grep -q b' 'grep -q x <<< \"\$y\"' 'true || grep -q x file'"

if [ $ERRORS -ne 0 ]; then
    echo "$ERRORS test(s) failed."
    exit 1
fi
echo "All lint-grep-q tests passed."
