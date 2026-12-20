#!/bin/bash

# Test suite for .claude/CLAUDE.md import reference (issue #78)
# Validates that the broken ${CLAUDE_PLUGIN_ROOT} import has been removed and
# exactly one @../CLAUDE.md line remains.

CLAUDE_MD=".claude/CLAUDE.md"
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

# Criterion 1: exactly one @../CLAUDE.md line in the file
check_criterion 'exactly one @../CLAUDE.md line' \
    "[ \"\$(grep -c '^@\.\./CLAUDE\.md$' '$CLAUDE_MD')\" = '1' ]"

# Criterion 2: no ${CLAUDE_PLUGIN_ROOT} imports anywhere in the file
check_criterion 'no ${CLAUDE_PLUGIN_ROOT} imports in the file' \
    "! grep -q 'CLAUDE_PLUGIN_ROOT' '$CLAUDE_MD'"

# Criterion 3: no other lines modified — verify other known content is intact
check_criterion 'line 1 is "# Claude Code Context" (unchanged)' \
    "[ \"\$(sed -n '1p' '$CLAUDE_MD')\" = '# Claude Code Context' ]"

check_criterion 'line 3 is "@../CLAUDE.md" (unchanged)' \
    "[ \"\$(sed -n '3p' '$CLAUDE_MD')\" = '@../CLAUDE.md' ]"

check_criterion '"## Version Control Rules" section still present (unchanged)' \
    "grep -q '## Version Control Rules' '$CLAUDE_MD'"

check_criterion '"## Dev Dependencies" section still present (unchanged)' \
    "grep -q '## Dev Dependencies' '$CLAUDE_MD'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All .claude/CLAUDE.md tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
