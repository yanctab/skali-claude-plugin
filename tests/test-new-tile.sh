#!/bin/bash

# Test suite for the new-tile skill, command and tile-researcher agent.
# new-tile is new-prd with a tile as its subject: the tile PRD keeps the
# eight PRD sections (so prd-to-issues and execute work on it) and adds the
# tile spec subsections. Skill and agent must agree on those headings.

SKILL="skills/new-tile/SKILL.md"
COMMAND="commands/new-tile.md"
AGENT="agents/tile-researcher.md"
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

get_frontmatter() { awk '/^---$/ {n++; next} n==1' "$1"; }

check_criterion 'skill, command and agent exist' \
    "test -f $SKILL && test -f $COMMAND && test -f $AGENT"

check_criterion 'skill frontmatter: name new-tile, model opus, not model-invocable' \
    "get_frontmatter $SKILL | grep -qx 'name: new-tile' && get_frontmatter $SKILL | grep -qx 'model: opus' && get_frontmatter $SKILL | grep -qx 'disable-model-invocation: true'"

check_criterion 'skill has the same allowed-tools as new-prd' \
    "[ \"\$(get_frontmatter $SKILL | grep '^allowed-tools:')\" = \"\$(get_frontmatter skills/new-prd/SKILL.md | grep '^allowed-tools:')\" ]"

check_criterion 'command imports the skill through CLAUDE_PLUGIN_ROOT' \
    "grep -qx '@\${CLAUDE_PLUGIN_ROOT}/skills/new-tile/SKILL.md' $COMMAND"

check_criterion 'agent frontmatter: name tile-researcher, model opus' \
    "get_frontmatter $AGENT | grep -qx 'name: tile-researcher' && get_frontmatter $AGENT | grep -qx 'model: opus'"

check_criterion 'agent has the same narrowed tools as prd-researcher' \
    "[ \"\$(get_frontmatter $AGENT | grep '^tools:')\" = \"\$(get_frontmatter agents/prd-researcher.md | grep '^tools:')\" ]"

# The eight PRD sections: required by the skill, written by the agent
for s in 'Problem Statement' 'Solution' 'User Stories' 'Implementation Decisions' 'Testing Decisions' 'Test plan' 'Out of Scope' 'Further Notes'; do
    check_criterion "PRD section '$s' is required by the skill and in the agent template" \
        "grep -qF -- '- \`## $s\`' $SKILL && grep -qx '## $s' $AGENT"
done

for s in 'T1' 'Stories:' 'Steps:' 'Expected:' 'Runs: tester' 'Runs: by hand'; do
    check_criterion "tile Test plan describes '$s'" \
        "awk '\$0 == \"## Test plan\" {f=1; next} /^## / {f=0} f' $AGENT | grep -qF '$s'"
done

check_criterion 'the skill says a tile PRD has the same eight sections' \
    "grep -q 'same eight sections' $SKILL"

# The tile spec subsections: required by the skill, written by the agent
for s in 'Tile' 'Actions and permissions' 'Data' 'API' 'Jobs' 'Settings' 'Pages' 'MCP'; do
    check_criterion "tile spec subsection '$s' is required by the skill and in the agent template" \
        "grep -qF -- '- \`### $s\`' $SKILL && grep -qx '### $s' $AGENT"
done

check_criterion 'the issue is filed with a PRD: title so prd-to-issues and execute accept it' \
    "grep -q 'skali-work feature create --title \"PRD: tile <id>\"' $SKILL && grep -q -- '--title \"PRD: tile <id>\"' $AGENT"

check_criterion 'file-mode does not invoke the researcher' \
    "grep -q 'Do NOT' $SKILL && grep -q 'invoke the .tile-researcher. agent in file-mode' $SKILL"

check_criterion 'the id is checked as a slug' \
    "grep -qF '^[a-z][a-z0-9]*\$' $SKILL"

check_criterion 'an id clash with a generic tile in skali/tiles/ is refused' \
    "grep -q 'skali/tiles/<id>/' $SKILL"

check_criterion 'the skill says where the tile lives: variant repo or skali repo' \
    "grep -q 'variant repo' $SKILL && grep -q 'skali repo' $SKILL"

check_criterion 'the agent does not interview and does not fabricate' \
    "grep -q 'Do NOT interview' $AGENT && grep -q 'do not fabricate' $AGENT"

check_criterion 'the agent writes a new file in a unique directory from mktemp' \
    "grep -qF 'PRD_FILE=\$(mktemp -d /tmp/tile-prd-XXXXXX)/prd.md' $AGENT"

check_criterion 'the agent files nothing when the Write fails' \
    "grep -qF 'If the Write fails, stop' $AGENT"

check_criterion 'the agent has no CLAUDE.md import' \
    "! grep -q 'CLAUDE\.md' $AGENT"

check_criterion 'the first slice is the tile folder from just new-tile' \
    "grep -q 'just new-tile <id>' $AGENT"

check_criterion 'README lists /skali:new-tile' \
    "grep -q '/skali:new-tile' README.md"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All new-tile tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
