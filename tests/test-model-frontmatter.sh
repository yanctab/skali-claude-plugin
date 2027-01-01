#!/bin/bash

# Test: every workflow skill and agent declares a model in frontmatter.
# Dumb-pipe agents/skills additionally declare effort: low.
#
# Strategy: extract YAML frontmatter from each file (between first and second
# --- delimiters) and grep for the expected model: and effort: values.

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

# ── Opus: planning-oriented skills and research agents ───────────────────────

check_criterion 'skills/planning-session/SKILL.md declares model: opus' \
    "get_frontmatter skills/planning-session/SKILL.md | grep -q '^model: opus$'"

check_criterion 'skills/prototype/SKILL.md declares model: opus' \
    "get_frontmatter skills/prototype/SKILL.md | grep -q '^model: opus$'"

check_criterion 'skills/new-prd/SKILL.md declares model: opus' \
    "get_frontmatter skills/new-prd/SKILL.md | grep -q '^model: opus$'"

check_criterion 'skills/prd-to-issues/SKILL.md declares model: opus' \
    "get_frontmatter skills/prd-to-issues/SKILL.md | grep -q '^model: opus$'"

check_criterion 'agents/prd-researcher.md declares model: opus' \
    "get_frontmatter agents/prd-researcher.md | grep -q '^model: opus$'"

check_criterion 'agents/issue-slicer.md declares model: opus' \
    "get_frontmatter agents/issue-slicer.md | grep -q '^model: opus$'"

check_criterion 'agents/loop-orchestrator.md declares model: opus' \
    "get_frontmatter agents/loop-orchestrator.md | grep -q '^model: opus$'"

# ── Sonnet: TDD implementation skills and agent ──────────────────────────────

check_criterion 'skills/execute/SKILL.md declares model: sonnet' \
    "get_frontmatter skills/execute/SKILL.md | grep -q '^model: sonnet$'"

check_criterion 'agents/issue-runner.md declares model: sonnet' \
    "get_frontmatter agents/issue-runner.md | grep -q '^model: sonnet$'"

# ── Haiku + effort: low: dumb-pipe skills and agents ─────────────────────────

check_criterion 'skills/commit/SKILL.md declares model: haiku' \
    "get_frontmatter skills/commit/SKILL.md | grep -q '^model: haiku$'"

check_criterion 'skills/commit/SKILL.md declares effort: low' \
    "get_frontmatter skills/commit/SKILL.md | grep -q '^effort: low$'"

check_criterion 'agents/test-runner.md declares model: haiku' \
    "get_frontmatter agents/test-runner.md | grep -q '^model: haiku$'"

check_criterion 'agents/test-runner.md declares effort: low' \
    "get_frontmatter agents/test-runner.md | grep -q '^effort: low$'"

check_criterion 'agents/lint-checker.md declares model: haiku' \
    "get_frontmatter agents/lint-checker.md | grep -q '^model: haiku$'"

check_criterion 'agents/lint-checker.md declares effort: low' \
    "get_frontmatter agents/lint-checker.md | grep -q '^effort: low$'"

check_criterion 'agents/pr-creator.md declares model: haiku' \
    "get_frontmatter agents/pr-creator.md | grep -q '^model: haiku$'"

check_criterion 'agents/pr-creator.md declares effort: low' \
    "get_frontmatter agents/pr-creator.md | grep -q '^effort: low$'"

check_criterion 'agents/ci-monitor.md declares model: haiku' \
    "get_frontmatter agents/ci-monitor.md | grep -q '^model: haiku$'"

check_criterion 'agents/ci-monitor.md declares effort: low' \
    "get_frontmatter agents/ci-monitor.md | grep -q '^effort: low$'"

# ── Opus + effort: high: pr-reviewer agent ───────────────────────────────────

check_criterion 'agents/pr-reviewer.md declares model: opus' \
    "get_frontmatter agents/pr-reviewer.md | grep -q '^model: opus$'"

check_criterion 'agents/pr-reviewer.md declares effort: high' \
    "get_frontmatter agents/pr-reviewer.md | grep -q '^effort: high$'"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All model-frontmatter tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
