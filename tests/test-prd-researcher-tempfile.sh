#!/bin/bash

# Test suite for prd-researcher agent - verifies mktemp-based temp file usage
# instead of hardcoded /tmp/prd-<slug>.md paths

PRD_AGENT="agents/prd-researcher.md"
ERRORS=0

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

# Criterion 1: no literal /tmp/prd-<slug>.md reference remains (angle-bracket placeholder form)
check_criterion "prd-researcher: no literal /tmp/prd-<slug>.md path" \
    "! grep -qF '/tmp/prd-<' '$PRD_AGENT'"

# Criterion 2: mktemp invocation assigned to a shell variable exists
check_criterion "prd-researcher: mktemp assigned to shell variable" \
    "grep -qE '[A-Z_]+=[[:space:]]*\\\$\(mktemp' '$PRD_AGENT'"

# Criterion 3: --body-file references the shell variable, not a literal path
check_criterion "prd-researcher: --body-file uses shell variable (not literal path)" \
    "grep -qE '\-\-body-file[[:space:]]+\\\$[A-Z_]+' '$PRD_AGENT'"

# Criterion 4: the shell variable is used by both the PRD write instruction
# and the gh issue create block (variable appears at least twice)
VAR_NAME=$(grep -oE '[A-Z_]+=[[:space:]]*\$\(mktemp' "$PRD_AGENT" 2>/dev/null | head -1 | sed 's/=.*//')
check_criterion "prd-researcher: shell variable used in both write step and gh issue create block" \
    "[ -n '$VAR_NAME' ] && [ \$(grep -cF '\$$VAR_NAME' '$PRD_AGENT') -ge 2 ]"

# Criterion 5: the Write tool refuses an existing file that it has not read,
# so mktemp makes a directory and the file in it is new
check_criterion "prd-researcher: mktemp makes a directory, the file in it is new" \
    "grep -qF 'PRD_FILE=\$(mktemp -d /tmp/prd-XXXXXX)/prd.md' '$PRD_AGENT'"
check_criterion "prd-researcher: files nothing when the Write fails" \
    "grep -qF 'If the Write fails, stop' '$PRD_AGENT'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All prd-researcher tempfile tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
