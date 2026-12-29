#!/usr/bin/env bash
# Lint for the plugin repo. Needs only jq and bash, so it runs in CI
# without the claude CLI.
set -euo pipefail
cd "$(dirname "$0")/.."

errors=0

for f in .claude-plugin/plugin.json hooks/hooks.json .claude/settings.json .skali.json; do
    if jq . "$f" > /dev/null 2>&1; then
        echo "ok   json   $f"
    else
        echo "FAIL json   $f"
        errors=$((errors + 1))
    fi
done

while IFS= read -r f; do
    if ! bash -n "$f" 2> /dev/null; then
        echo "FAIL syntax $f"
        errors=$((errors + 1))
    fi
done < <(find hooks scripts tests -name '*.sh' -type f | sort; find bin -type f | sort)

while IFS= read -r f; do
    if [[ ! -x "$f" ]]; then
        echo "FAIL not executable $f"
        errors=$((errors + 1))
    fi
done < <(find hooks scripts -name '*.sh' -type f | sort; find bin -type f | sort)

# grep -q stops reading at the first match, so the program before it in a pipe
# can die of SIGPIPE, and pipefail makes the whole pipe fail although the match
# was there. Read the output first and give it to grep as a here-string.
# tests/ is left out: the test files there do not set pipefail.
pipes="$(awk '
    FNR == 1 { piped = 0 }
    /^[[:space:]]*#/ { piped = 0; next }
    {
        if (((piped ? "|" : "") $0) ~ /(^|[^|])\|[[:space:]]*grep([[:space:]]+-[A-Za-z]+)*[[:space:]]+-[A-Za-z]*q/) print FILENAME ":" FNR ": " $0
        piped = ($0 ~ /(^|[^|])\|[[:space:]]*$/)
    }' bin/* $(find hooks scripts -name '*.sh' -type f | sort))"
while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    echo "FAIL pipe into grep -q $line"
    errors=$((errors + 1))
done <<< "$pipes"

if [[ $errors -ne 0 ]]; then
    echo "$errors lint problem(s)."
    exit 1
fi
echo "Lint passed."
