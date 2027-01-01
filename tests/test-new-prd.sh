#!/bin/bash

# Test suite for the sections a PRD must have: the template, new-prd
# file-mode and the prd-researcher shape.

SKILL="skills/new-prd/SKILL.md"
TEMPLATE=".claude/prd-template.md"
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

# The text of one ## section of a file, without its heading
section() { awk -v h="## $2" '$0 == h {f=1; next} /^## / {f=0} f' "$1"; }

# The template: Test plan with its scenario shape, Chosen design optional
for s in 'Stories:' 'Steps:' 'Expected:' 'Runs: tester' 'Runs: by hand'; do
    check_criterion "template Test plan describes '$s'" \
        "section $TEMPLATE 'Test plan' | grep -qF '$s'"
done

check_criterion 'template Test plan numbers its scenarios' \
    "section $TEMPLATE 'Test plan' | grep -q 'T1' && section $TEMPLATE 'Test plan' | grep -qi 'numbered'"

check_criterion 'template has Chosen design, only when a design was chosen' \
    "section $TEMPLATE 'Chosen design' | grep -qi 'optional.*only when a design was chosen'"

# file-mode: the eight sections it requires, one bullet each in step 2.2
required_sections() {
    awk '/^### Step 2\.2 /{f=1; next} /^##/{f=0} f' "$SKILL" | sed -n 's/^- `## \(.*\)`$/\1/p'
}

check_criterion 'new-prd requires eight sections, Test plan among them' \
    "[ \"\$(required_sections | wc -l)\" -eq 8 ] && required_sections | grep -qx 'Test plan'"

check_criterion 'new-prd says eight' \
    "grep -q 'all eight required section headings' $SKILL"

check_criterion 'new-prd does not require Chosen design' \
    "! required_sections | grep -qx 'Chosen design' && grep -q 'Chosen design. is optional' $SKILL"

check_criterion 'every section new-prd requires is in the template' \
    "required_sections | while read -r s; do grep -qx \"## \$s\" $TEMPLATE || exit 1; done"

FIXTURE="tests/fixtures/prd-without-test-plan.md"

missing_sections() {
    required_sections | while read -r s; do grep -qx "## $s" "$1" || echo "$s"; done
}

check_criterion 'the fixture is a titled PRD that lacks only Test plan' \
    "grep -q '^# ' $FIXTURE && [ \"\$(missing_sections $FIXTURE)\" = 'Test plan' ]"

# The researcher writes the shape that file-mode accepts
AGENT="agents/prd-researcher.md"

shape() { awk '$0 == "<prd-template>" {f=1; next} $0 == "</prd-template>" {f=0} f' "$AGENT"; }

check_criterion 'prd-researcher shape has every section new-prd requires' \
    "required_sections | while read -r s; do shape | grep -qx \"## \$s\" || exit 1; done"

for s in 'T1' 'Stories:' 'Steps:' 'Expected:' 'Runs: tester' 'Runs: by hand'; do
    check_criterion "prd-researcher Test plan describes '$s'" \
        "shape | awk '\$0 == \"## Test plan\" {f=1; next} /^## / {f=0} f' | grep -qF '$s'"
done

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All new-prd tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
