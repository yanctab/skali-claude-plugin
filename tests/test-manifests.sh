#!/bin/bash

# Test suite for the plugin manifest (.claude-plugin/plugin.json)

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


PLUGIN_JSON=".claude-plugin/plugin.json"

check_criterion "plugin.json name is \"skali\"" \
    "[ \"\$(jq -r .name $PLUGIN_JSON)\" = skali ]"

check_criterion "plugin.json version is semver (X.Y.Z)" \
    "jq -r .version $PLUGIN_JSON | grep -qE \"^[0-9]+\.[0-9]+\.[0-9]+\$\""

check_criterion "plugin.json repository is the skali-claude-plugin repo" \
    "[ \"\$(jq -r .repository $PLUGIN_JSON)\" = https://github.com/yanctab/skali-claude-plugin ]"

check_criterion "plugin.json description mentions the just recipe contract" \
    "jq -r .description $PLUGIN_JSON | grep -q \"just recipe contract\""

check_criterion "plugin.json license is Apache-2.0" \
    "[ \"\$(jq -r .license $PLUGIN_JSON)\" = Apache-2.0 ]"

check_criterion "plugin.json author.name is yanctab" \
    "[ \"\$(jq -r .author.name $PLUGIN_JSON)\" = yanctab ]"

check_criterion "plugin.json dependencies is a JSON array" \
    "jq -e \".dependencies | type == \\\"array\\\"\" $PLUGIN_JSON > /dev/null"

check_criterion "plugin.json depends on frontend-design from claude-plugins-official" \
    "jq -e '.dependencies | any(.name == \"frontend-design\" and .marketplace == \"claude-plugins-official\")' $PLUGIN_JSON > /dev/null"

check_criterion "plugin.json engines.claudeCode is a non-empty string" \
    "[ -n \"\$(jq -r \".engines.claudeCode // empty\" $PLUGIN_JSON)\" ]"


echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All manifest tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
