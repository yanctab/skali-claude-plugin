#!/usr/bin/env bash
# refuse-push-to-main.sh
# Refuses git push when the target ref is main or master.
# Silent on allow. Writes a one-line refusal to stderr and exits 2 on deny.
#
# Hook event: PreToolUse
# Matcher: Bash

set -euo pipefail

# Read the PreToolUse JSON payload from stdin
payload="$(cat)"

# Extract tool_input.command; empty string if absent
command="$(printf '%s' "$payload" | jq -r '.tool_input.command // empty' 2>/dev/null || true)"

# If jq is absent or field is missing, allow silently
if [[ -z "$command" ]]; then
    exit 0
fi

# Only gate on git push invocations
if ! printf '%s' "$command" | grep -qE '^(env[[:space:]]+[^=]+=\S+[[:space:]]+)*git(\s+-C\s+\S+)?\s+push(\s|$)'; then
    exit 0
fi

# Tokenise the git push command into an array, skipping flags and 'git push' itself
# Strip the 'git push' prefix (possibly with env/flags before 'push')
push_args="$(printf '%s' "$command" | sed -E 's/^(env[[:space:]]+[^=]+=\S+[[:space:]]+)*git([[:space:]]+-C[[:space:]]+\S+)?[[:space:]]+push//')"

# Parse positional (non-flag) arguments after 'git push'
positional_args=()
while IFS= read -r token; do
    # Skip flags (start with -)
    if [[ "$token" != -* && -n "$token" ]]; then
        positional_args+=("$token")
    fi
done < <(printf '%s\n' $push_args)

# Check each positional arg for forbidden refs
# Forbidden: main, master, refs/heads/main, refs/heads/master,
#            <src>:main, <src>:master, <src>:refs/heads/main, <src>:refs/heads/master
is_forbidden_ref() {
    local ref="$1"
    # Strip any <src>: prefix (refspec like HEAD:main)
    local target="${ref##*:}"
    case "$target" in
        main|master|refs/heads/main|refs/heads/master)
            return 0
            ;;
    esac
    return 1
}

for arg in "${positional_args[@]+"${positional_args[@]}"}"; do
    if is_forbidden_ref "$arg"; then
        echo "Refusing to push directly to main/master. Open a feature branch and use gh pr create to submit a pull request." >&2
        exit 2
    fi
done

exit 0
