#!/bin/bash

# Test: claude plugin validate . detects broken YAML frontmatter and exits non-zero.
#
# Strategy: stage tests/fixtures/broken-frontmatter.md into a temporary minimal
# plugin tree under commands/, run claude plugin validate . from that tree,
# assert a non-zero exit code, assert the output names the fixture filename,
# then remove the temp tree.

if ! command -v claude >/dev/null 2>&1; then
    echo "SKIP: claude CLI not installed — frontmatter tests require it (run locally or via just setup)"
    exit 0
fi

ERRORS=0
FIXTURE="tests/fixtures/broken-frontmatter.md"
TMPDIR_PLUGIN="$(mktemp -d)"

cleanup() {
    rm -rf "$TMPDIR_PLUGIN"
}
trap cleanup EXIT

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

# Build a minimal plugin tree in the temp directory
mkdir -p "$TMPDIR_PLUGIN/.claude-plugin" "$TMPDIR_PLUGIN/commands"
cat > "$TMPDIR_PLUGIN/.claude-plugin/plugin.json" << 'EOF'
{
  "name": "test-broken-frontmatter",
  "version": "1.0.0",
  "description": "Temporary plugin tree for frontmatter test",
  "author": {"name": "test"},
  "license": "MIT",
  "dependencies": []
}
EOF

# Stage the fixture into the commands directory
cp "$FIXTURE" "$TMPDIR_PLUGIN/commands/broken-frontmatter.md"

# Run claude plugin validate and capture output + exit code
VALIDATE_OUTPUT="$(cd "$TMPDIR_PLUGIN" && claude plugin validate . 2>&1)"
VALIDATE_EXIT=$?

# Criterion 7a: claude plugin validate exits non-zero when frontmatter is broken
check_criterion 'claude plugin validate exits non-zero for broken frontmatter' \
    "[ $VALIDATE_EXIT -ne 0 ]"

# Criterion 7b: validate output names the fixture filename
check_criterion 'validate output names the broken-frontmatter.md fixture' \
    "echo \"\$VALIDATE_OUTPUT\" | grep -q 'broken-frontmatter'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All lint-frontmatter tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
