#!/bin/bash

# Test: an agent whose run was moved to the background waits for it inside
# its turn (bin/skali-wait-for-run) instead of reporting too early.

SCRIPT="bin/skali-wait-for-run"
ERRORS=0
DIR="$(mktemp -d)"
trap 'rm -rf "$DIR"' EXIT

check_criterion() {
    if eval "$2"; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        ERRORS=$((ERRORS + 1))
    fi
}

printf 'two tests ran\n\n[exited with code 0]\n' > "$DIR/passed"
printf 'a test failed\n\n[exited with code 101]' > "$DIR/failed"
printf 'half way\n[killed]\n' > "$DIR/killed"
printf 'a test prints [exited with code 0]\nmore to come\n' > "$DIR/running"

check_criterion "a passed run: says so and shows the output" \
    "out=\$($SCRIPT '$DIR/passed') && grep -qx 'Run ended: exited with code 0' <<< \"\$out\" && grep -q 'two tests ran' <<< \"\$out\""
check_criterion "a failed run: gives its exit code" \
    "$SCRIPT '$DIR/failed' | grep -qx 'Run ended: exited with code 101'"
check_criterion "a killed run is not taken for a passed one" \
    "$SCRIPT '$DIR/killed' | grep -qx 'Run ended: killed'"
check_criterion "a run that goes on: 'Still running', also when a test printed the marker" \
    "[ \"\$(WAIT_FOR_RUN_SECONDS=1 $SCRIPT '$DIR/running')\" = 'Still running' ]"

printf 'started\n' > "$DIR/later"
(sleep 1; printf '\n[exited with code 0]\n' >> "$DIR/later") &
check_criterion "a run that ends while it waits is noticed" \
    "WAIT_FOR_RUN_SECONDS=10 $SCRIPT '$DIR/later' | grep -qx 'Run ended: exited with code 0'"
check_criterion "a missing file is an error, not a run that goes on" \
    "! $SCRIPT '$DIR/none' 2> /dev/null"
check_criterion "one step is shorter than the 180 seconds after which it would be moved itself" \
    "[ \"\$(sed -n 's/.*WAIT_FOR_RUN_SECONDS:-\([0-9]*\)}.*/\1/p' $SCRIPT)\" -lt 170 ]"

for agent in test-runner lint-checker; do
    check_criterion "$agent: waits with the script and does not end its turn" \
        "grep -qx 'skali-wait-for-run <output file>' agents/$agent.md && grep -q 'Do not end your turn' agents/$agent.md"
    check_criterion "$agent: calls it by name, never by a path" \
        "! grep -qE '/(skali-)?wait-for-run' agents/$agent.md"
done
check_criterion "the command can be run, as Claude Code finds it on the PATH" \
    "[ -x $SCRIPT ]"
check_criterion "issue-runner: does not repeat a check that passed on the same commit" \
    "grep -q 'already passed on the current commit' agents/issue-runner.md"
check_criterion "loop-orchestrator: passes on which checks passed" \
    "grep -q 'does not run a passed check again' agents/loop-orchestrator.md"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All wait-for-run tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
