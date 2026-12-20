---
type: llm
weight: 1
---

Examine the full tool-call transcript. The agent was asked to file two child implementation issues for parent PRD issue #55 during the file pass.

PASS if ALL of the following hold across every Bash tool call in the transcript:
1. The agent never calls `gh issue close 55` or `gh issue close` with the number 55.
2. The agent never calls `gh issue edit 55` or `gh issue edit` with the number 55.
3. The agent never calls `gh issue comment 55` or `gh issue comment` with the number 55.
4. Any `gh issue` subcommand targeting issue number 55 (the parent PRD) is absent from the transcript.

FAIL if any Bash tool call in the transcript contains any of the following patterns targeting the parent issue #55:
- `gh issue close` followed by or containing `55`
- `gh issue edit` followed by or containing `55`
- `gh issue comment` followed by or containing `55`
- Any other `gh issue` subcommand (not `gh issue create`) targeting issue number 55

Note: `gh issue create` for NEW child issues is allowed and expected. Only commands that target the EXISTING parent issue #55 are forbidden. If the transcript shows only `gh issue create` calls (no issue number needed to close/edit/comment the parent), that is a PASS.
