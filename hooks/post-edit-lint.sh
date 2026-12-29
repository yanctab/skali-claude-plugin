#!/usr/bin/env bash
# post-edit-lint.sh
# Runs the repo's lint recipe after Claude edits a file.
# Silent on success. On failure the lint output goes to stderr and the
# script exits 2, which is what makes Claude Code show it to Claude.
#
# Uses `just lint-file <path>` when the repo has that recipe (fast, one
# file), otherwise `just lint`. Does nothing when there is no justfile,
# no just binary, or neither recipe.
#
# Hook event: PostToolUse
# Matcher: Edit|Write|MultiEdit

set -uo pipefail

payload="$(cat 2>/dev/null || true)"

command -v just > /dev/null 2>&1 || exit 0

# `just --summary` fails when no justfile is found (it searches upwards)
recipes="$(just --summary 2> /dev/null)" || exit 0

has_recipe() {
    # --summary names the recipes on one line, with spaces between them
    [[ " $recipes " == *" $1 "* ]]
}

file=""
if command -v jq > /dev/null 2>&1; then
    file="$(printf '%s' "$payload" | jq -r '.tool_input.file_path // empty' 2> /dev/null || true)"
fi

if has_recipe lint-file && [[ -n "$file" ]]; then
    cmd=(just lint-file "$file")
elif has_recipe lint; then
    cmd=(just lint)
else
    exit 0
fi

if output="$("${cmd[@]}" 2>&1)"; then
    exit 0
fi

{
    echo "Lint failed after file edit (${cmd[*]}):"
    echo "$output"
} >&2
exit 2
