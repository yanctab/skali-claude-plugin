---
description: Keep track of the open PRDs and spread them over the developer's Claude sessions, one PRD per session. Use when the developer asks this session to orchestrate or coordinate, which session should do what, or what to work on next.
allowed-tools: Read, Glob, Grep, Skill, ListAgents, SendMessage, Bash(${CLAUDE_PLUGIN_ROOT}/scripts/list-prds.sh), Bash(gh issue view *), Bash(gh issue list *), Bash(gh pr list *), Bash(gh pr view *), Bash(gh pr ready *), Bash(gh pr edit * --add-reviewer *), Bash(skali-maintainer), Bash(git fetch *), Bash(git worktree list)
---

@${CLAUDE_PLUGIN_ROOT}/skills/orchestrate/SKILL.md
