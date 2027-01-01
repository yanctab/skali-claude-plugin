---
description: Explore an idea before it is planned, one question at a time, with a private page that shows the solution, then write the brief ./prototype.md and offer to start planning. Takes an optional topic.
model: opus
disable-model-invocation: true
allowed-tools: Skill, Artifact, Write, Read, Glob, Grep, Agent, Bash
---

@${CLAUDE_PLUGIN_ROOT}/skills/prototype/SKILL.md

@${CLAUDE_PLUGIN_ROOT}/skills/designer/prototypes.md

The topic (empty when none was given): $ARGUMENTS
