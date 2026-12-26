---
description: Make this session a worker for the session that orchestrates. It carries out the PRD or issue it is given and reports back. Use when the developer or the orchestrating session wants this session to be a worker.
allowed-tools: Read, Glob, Grep, Skill, ListAgents, SendMessage, Bash
---

@${CLAUDE_PLUGIN_ROOT}/skills/worker/SKILL.md

The orchestrating session (empty when it is not started yet): $ARGUMENTS
