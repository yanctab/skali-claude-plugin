#!/bin/bash

# Test suite for the just contract: the plugin repo itself, its CI and its rules use just, never make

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


check_criterion "justfile exists and there is no Makefile" \
    "test -f justfile && ! test -e Makefile"

for r in build lint test clean install setup release package docs; do
    check_criterion "justfile has a $r recipe" \
        "grep -qE \"^$r( [a-z:]+)*:\" justfile"
done

check_criterion "every recipe has a doc comment on the line above it" \
    "! awk '/^[a-z][a-z-]*( [a-z:]+)*:/ && prev !~ /^#/ {bad=1} {prev=\$0} END {exit !bad}' justfile"

check_criterion "recipes are thin: each of lint, test, setup, release calls a script" \
    "for r in lint test setup release; do test -x scripts/\$r.sh || exit 1; done"

check_criterion "setup installs just, jq, gh and the claude CLI when absent" \
    "for t in just jq gh claude; do grep -q \"command -v \$t\" scripts/setup.sh || exit 1; done"

check_criterion "lint is CI-safe: it does not need the claude CLI" \
    "! grep -q \"claude plugin validate\" scripts/lint.sh justfile"

check_criterion "CI installs just and calls only just recipes" \
    "grep -q setup-just .github/workflows/ci.yml && grep -q \"just lint\" .github/workflows/ci.yml && grep -q \"just test\" .github/workflows/ci.yml && ! grep -q \"make \" .github/workflows/ci.yml"

check_criterion "release workflow installs just and calls only just recipes" \
    "grep -q setup-just .github/workflows/release.yml && ! grep -q \"make \" .github/workflows/release.yml"

check_criterion "CI workflows do not install the claude CLI" \
    "! grep -q install.sh .github/workflows/ci.yml .github/workflows/release.yml"

check_criterion "CLAUDE.md states the just rule and lists the fixed recipe names" \
    "grep -q \"Always Use just Recipes\" CLAUDE.md && for r in setup dev build lint test package docs release new-tile; do grep -q \"just \$r\" CLAUDE.md || exit 1; done"

check_criterion "no make invocation is left in agents, skills, commands, hooks or CLAUDE.md" \
    "! grep -rnE \"(^|[^a-z-])make (setup|build|lint|test|clean|install|release|package|docs)\b|Bash\(make|Makefile\" agents skills commands hooks CLAUDE.md"

check_criterion "no ywflow reference is left in agents, skills, commands or hooks" \
    "! grep -rn \"ywflow\" agents skills commands hooks CLAUDE.md"

check_criterion "tests/fixtures/broken-frontmatter.md exists" \
    "test -f tests/fixtures/broken-frontmatter.md"

check_criterion "hooks/hooks.json wires every hook script that exists" \
    "for h in hooks/*.sh hooks/pre-tool-use/*.sh; do grep -q \"\$(basename \$h)\" hooks/hooks.json || exit 1; done"


echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All just contract tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
