#!/bin/bash

# Test suite for the prototype skill. The skill is prose, so these check what
# it tells Claude to do.

SKILL="skills/prototype/SKILL.md"
COMMAND="commands/prototype.md"
ERRORS=0

check_criterion() {
    if eval "$2"; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        ERRORS=$((ERRORS + 1))
    fi
}

get_frontmatter() { awk '/^---$/{c++; if(c==2) exit} c==1 && !/^---$/{print}' "$1"; }

for f in $SKILL $COMMAND; do
    check_criterion "$f declares model: opus" "get_frontmatter $f | grep -qx 'model: opus'"
    check_criterion "$f is started only by the developer" \
        "get_frontmatter $f | grep -qx 'disable-model-invocation: true'"
    check_criterion "$f has a description" "get_frontmatter $f | grep -q '^description: .'"
    check_criterion "$f has the tools it needs" \
        "get_frontmatter $f | grep -qx 'allowed-tools: Skill, Artifact, Write, Read, Glob, Grep, Agent, Bash'"
done
check_criterion "the skill is named prototype" "get_frontmatter $SKILL | grep -qx 'name: prototype'"
check_criterion "the command includes the skill" "grep -qxF '@\${CLAUDE_PLUGIN_ROOT}/$SKILL' $COMMAND"

# a file's text on one line, so that a phrase may wrap
says() { tr -s '\n ' ' ' < $SKILL | grep -qF -- "$1"; }

check_criterion "it loads frontend-design at the start" \
    "says 'At the start, load the \`frontend-design:frontend-design\` skill with the Skill tool'"
check_criterion "it stops when that cannot be loaded" \
    "says 'If it cannot be loaded, stop and say that the frontend-design plugin is missing'"

check_criterion "the command passes on the topic" "grep -qF '\$ARGUMENTS' $COMMAND"
check_criterion "without a topic it says it is ready and waits" \
    "says 'The topic is optional' && says 'say that you are ready, and wait for the developer'"

check_criterion "it asks one question at a time, each with a recommended answer" \
    "says 'Ask one question at a time, each with your recommended answer'"

METHOD="skills/designer/prototypes.md"
check_criterion "for a screen it follows the shared prototype method" \
    "says '\`skills/designer/prototypes.md\`' && says '\`\${CLAUDE_PLUGIN_ROOT}/$METHOD\`' && grep -qxF '@\${CLAUDE_PLUGIN_ROOT}/$METHOD' $COMMAND"
check_criterion "with no screen it makes a private self-contained mock page" \
    "says 'With no screen' && says 'one self-contained HTML page' && says 'terminal output, a state diagram or example requests and answers' && says 'never share it'"
check_criterion "it writes no real code and nothing in the repo" \
    "says 'Never write real code, make no branch, and put nothing in the repo'"

check_criterion "it writes the brief ./prototype.md" "says 'write \`./prototype.md\`'"
for section in 'Problem' 'Explored and rejected' 'Decisions' 'Chosen design' 'Open questions'; do
    check_criterion "the brief has the section $section" "grep -q '^- \`## $section\`' $SKILL"
done
check_criterion "the chosen design has the designer's shape" \
    "says 'each with its kit component, variant and tone' && says 'the layout at each width' && says 'every text a person reads' && says 'the empty, loading and error states' && says 'what each action does' && says 'what needs a change in the kit'"
check_criterion "the brief has the page's link" "says \"the page's link\""

check_criterion "it asks whether to start planning from the brief" \
    "says 'ask the developer whether to start planning from the brief'"
check_criterion "on yes it loads planning-session with the Skill tool and the brief" \
    "says 'On their yes, load \`skali:planning-session\` with the Skill tool and \`./prototype.md\` as the argument, in this session'"
check_criterion "Claude may load the planning session" \
    "! grep -q 'disable-model-invocation' commands/planning-session.md"

check_criterion "the README lists the command" "grep -qF '| \`/skali:prototype [topic]\` |' README.md"
check_criterion "the README describes the session" "grep -qF '**\`/skali:prototype [topic]\`**' README.md"
check_criterion "the README shows the flow from prototype to planning" \
    "grep -qF '/skali:prototype → /skali:planning-session → /skali:execute <issue>' README.md"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All prototype tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
