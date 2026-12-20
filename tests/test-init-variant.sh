#!/bin/bash

# Test suite for the init-variant skill and command: the parts of the variant hook-up that must not get lost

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


SKILL="skills/init-variant/SKILL.md"
COMMAND="commands/init-variant.md"

get_frontmatter() { awk '/^---$/ {n++; next} n==1' "$1"; }

check_criterion "skill and command exist" \
    "test -f $SKILL && test -f $COMMAND"

check_criterion "skill frontmatter names it init-variant" \
    "get_frontmatter $SKILL | grep -q \"^name: init-variant\$\""

check_criterion "skill declares a model" \
    "get_frontmatter $SKILL | grep -qE \"^model: (opus|sonnet|haiku)\$\""

check_criterion "skill is not model-invocable" \
    "get_frontmatter $SKILL | grep -q \"^disable-model-invocation: true\$\""

check_criterion "skill may run just and git, and nothing from make" \
    "get_frontmatter $SKILL | grep \"^allowed-tools:\" | grep -q \"Bash(just \*)\" && ! get_frontmatter $SKILL | grep -q \"make\""

check_criterion "command imports the skill through CLAUDE_PLUGIN_ROOT" \
    "grep -qx \"@\\\${CLAUDE_PLUGIN_ROOT}/skills/init-variant/SKILL.md\" $COMMAND"

check_criterion "skali is added as a git submodule" \
    "grep -q \"git submodule add\" $SKILL"

check_criterion "default skali source is the yanctab/skali repo" \
    "grep -q \"https://github.com/yanctab/skali.git\" $SKILL"

check_criterion "the submodule is pinned to a version" \
    "grep -q \"git -C skali checkout\" $SKILL"

check_criterion "the variant file is variants/<name>.toml with a tiles list" \
    "grep -q \"variants/<name>.toml\" $SKILL && grep -q \"^tiles = \" $SKILL"

check_criterion "the justfile imports skali/skali.just" \
    "grep -qx \"import 'skali/skali.just'\" $SKILL"

check_criterion "the hook-up points are checked before files are created" \
    "grep -q \"skali/skali.just\" $SKILL && grep -q \"Do not invent the missing parts\" $SKILL"

check_criterion "the hook-up is verified with just --list" \
    "grep -qx \"just --list\" $SKILL"

check_criterion "edits inside the skali submodule are denied in the variant settings" \
    "grep -q \"Edit(/skali/\*\*)\" $SKILL"

check_criterion "variant settings allow Bash(just *)" \
    "grep -q \"\\\"Bash(just \*)\\\"\" $SKILL"

check_criterion "CI checks out submodules" \
    "grep -q \"submodules: recursive\" $SKILL"

check_criterion "AGENTS.md is written and CLAUDE.md imports it" \
    "grep -q \"### .AGENTS.md.\" $SKILL && grep -qx \"@AGENTS.md\" $SKILL"

check_criterion "existing files are never overwritten silently" \
    "grep -q \"Never overwrite an existing file\" $SKILL"

check_criterion "git add is by name, never everything" \
    "grep -q \"Never\" $SKILL && grep -q \"git add -A\" $SKILL"

check_criterion "no commit is made on main in an empty repo" \
    "grep -q \"do not commit\" $SKILL"

check_criterion "no real secret is ever written" \
    "grep -q \"Never write a real secret\" $SKILL"


echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All init-variant tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
