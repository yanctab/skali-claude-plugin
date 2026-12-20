#!/bin/bash

# Test suite for .claude/settings.json of the plugin repo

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


SETTINGS_JSON=".claude/settings.json"

check_criterion "settings.json allows Bash(just *)" \
    "jq -e \".permissions.allow | index(\\\"Bash(just *)\\\")\" $SETTINGS_JSON > /dev/null"

check_criterion "settings.json does not allow Bash(make *)" \
    "! jq -e \".permissions.allow | index(\\\"Bash(make *)\\\")\" $SETTINGS_JSON > /dev/null"

check_criterion "no settings.local.json is committed (it is personal)" \
    "! git ls-files --error-unmatch .claude/settings.local.json > /dev/null 2>&1"


echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All settings tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
