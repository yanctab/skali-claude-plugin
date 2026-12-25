---
description: Put pull requests into the test environment with just try, or go back to plain main without a number
argument-hint: "[pull request numbers]"
disable-model-invocation: true
allowed-tools: Bash(just --show try), Bash(just try), Bash(just try *)
---

@${CLAUDE_PLUGIN_ROOT}/skills/try/SKILL.md

Pull request numbers given: $ARGUMENTS
