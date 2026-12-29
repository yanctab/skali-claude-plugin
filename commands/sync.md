---
description: Bring the work of a finished PRD, or the main of a repo, from Gitea to GitHub, as a pull request that the developer merges there. Only the session that orchestrates does it; another one gives the developer the commands. Use when a PRD is finished or the developer asks to sync to GitHub.
model: sonnet
argument-hint: "[PRD | repo]"
allowed-tools: Read, Bash(skali-work where), Bash(skali-work feature list), Bash(skali-work feature stories *), Bash(git submodule status), Bash(just --justfile * sync *)
---

@${CLAUDE_PLUGIN_ROOT}/skills/sync/SKILL.md
