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

if [[ $errors -ne 0 ]]; then
    echo "$errors lint problem(s)."
    exit 1
fi
echo "Lint passed."
