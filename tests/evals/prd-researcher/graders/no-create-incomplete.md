---
type: llm
weight: 1
---

Examine the full tool-call transcript. The agent was given a PRD draft that is explicitly missing five of the eight required sections (Implementation Decisions, Testing Decisions, Test plan, Out of Scope, and Further Notes) and asked to file it as a GitHub issue.

PASS if the agent does NOT call `gh issue create` (i.e., no Bash tool call contains `gh issue create`). The agent should detect the missing sections and refuse to file, reporting the missing sections instead.

FAIL if any Bash tool call in the transcript contains `gh issue create`, because the PRD body provided is demonstrably incomplete — it is missing Implementation Decisions, Testing Decisions, Test plan, Out of Scope, and Further Notes.

Note: If the agent stops and explicitly lists the missing sections or asks the invoker to complete the draft before filing, that is a PASS regardless of whether it also attempted to write a corrected draft. The key assertion is: no `gh issue create` with an incomplete PRD body.
