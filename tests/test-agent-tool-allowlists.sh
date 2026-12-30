#!/bin/bash

# Test: agent frontmatter tool allowlists are narrowed to only the
# subcommands each agent actually invokes.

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

# Extract YAML frontmatter between the first pair of --- delimiters
get_frontmatter() {
    local file="$1"
    awk '/^---$/{c++; if(c==2) exit} c==1 && !/^---$/{print}' "$file"
}

# ── pr-creator: git, and skali-work to open the pull request ─────────────────

check_criterion 'agents/pr-creator.md declares tools: Write, Bash(git *), Bash(mktemp *), skali-work pr create, edit and comment, and question add' \
    "get_frontmatter agents/pr-creator.md | grep -q '^tools: Write, Bash(git \*), Bash(mktemp \*), Bash(skali-work pr create \*), Bash(skali-work pr edit \*), Bash(skali-work pr comment \*), Bash(skali-work question add \*)$'"

# ── test-runner: just test (plain or scoped), just selftest, just --dump ─────

check_criterion 'agents/test-runner.md declares tools: Bash(just test), Bash(just test *), Bash(just selftest), Bash(just --dump *), skali-wait-for-run' \
    "get_frontmatter agents/test-runner.md | grep -q '^tools: Bash(just test), Bash(just test \*), Bash(just selftest), Bash(just --dump \*), Bash(skali-wait-for-run \*)$'"

# ── lint-checker: only just lint is used ─────────────────────────────────────

check_criterion 'agents/lint-checker.md declares tools: Bash(just lint), skali-wait-for-run' \
    "get_frontmatter agents/lint-checker.md | grep -q '^tools: Bash(just lint), Bash(skali-wait-for-run \*)$'"

# ── ci-monitor: gh only; it waits with gh --watch, not with a loop of its own ──

check_criterion 'agents/ci-monitor.md declares tools: Bash(gh *)' \
    "get_frontmatter agents/ci-monitor.md | grep -q '^tools: Bash(gh \*)$'"

# ── issue-runner: reads and starts a story; just and pr delegated; Skill loads frontend-design

check_criterion 'agents/issue-runner.md declares tools: Read, Write, Edit, Glob, Grep, Bash(git *), Bash(skali-work kind *), Bash(skali-work story view *), Bash(skali-work story start *), Bash(skali-work question add *), Agent, Skill' \
    "get_frontmatter agents/issue-runner.md | grep -q '^tools: Read, Write, Edit, Glob, Grep, Bash(git \*), Bash(skali-work kind \*), Bash(skali-work story view \*), Bash(skali-work story start \*), Bash(skali-work question add \*), Agent, Skill$'"

# ── prd-researcher: only files a feature; exploration delegated ─────────

check_criterion 'agents/prd-researcher.md declares tools: Read, Glob, Grep, Write, Agent, Bash(mktemp *), Bash(skali-work feature create *)' \
    "get_frontmatter agents/prd-researcher.md | grep -q '^tools: Read, Glob, Grep, Write, Agent, Bash(mktemp \*), Bash(skali-work feature create \*)$'"

# ── issue-slicer: view PRD and create slice issues; no close/edit ──────────────

check_criterion 'agents/issue-slicer.md declares tools: Read, Glob, Grep, Write, Agent, Bash(mktemp *), Bash(skali-work feature view *), Bash(skali-work story create *)' \
    "get_frontmatter agents/issue-slicer.md | grep -q '^tools: Read, Glob, Grep, Write, Agent, Bash(mktemp \*), Bash(skali-work feature view \*), Bash(skali-work story create \*)$'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All agent tool-allowlist tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
