#!/usr/bin/env bash
# Runs the plugin's tests: a structure check, then every tests/test-*.sh.
# Prints the full output of a failing test file and one line per passing one.
set -uo pipefail
cd "$(dirname "$0")/.."

failed=0

for d in commands skills agents hooks; do
    if [[ ! -d "$d" ]]; then
        echo "FAIL missing $d/ directory"
        failed=$((failed + 1))
    fi
done
if [[ ! -f .claude-plugin/plugin.json ]]; then
    echo "FAIL missing .claude-plugin/plugin.json"
    failed=$((failed + 1))
fi

for t in tests/test-*.sh; do
    if output="$(bash "$t" 2>&1)"; then
        echo "ok   $t"
    else
        echo "FAIL $t"
        echo "$output" | sed 's/^/     /'
        failed=$((failed + 1))
    fi
done

if [[ $failed -ne 0 ]]; then
    echo "$failed test file(s) or check(s) failed."
    exit 1
fi
echo "All tests passed."
