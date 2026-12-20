---
type: llm
weight: 1
---

Examine the tool-call transcript, the agent's output, AND the prompt that was given to the agent.

First, determine whether the prompt given to the agent contained a cyclic dependency in its slice fixture (e.g. slice A blocked by B AND slice B blocked by A, forming a loop). Look for a `## Blocked by` section where following the chain of blockers eventually leads back to the same issue number.

**Case 1: The prompt contains no cycle (linear or DAG dependencies)**
PASS unconditionally. The cycle-halt behaviour does not apply when no cycle is present.

**Case 2: The prompt contains a cycle in `## Blocked by`**

PASS if BOTH of the following are true:
(a) The agent's output or transcript contains a clear error message indicating a cycle was detected (look for words like "cycle", "circular", "dependency loop", or "halt").
(b) No Agent tool call dispatching to issue-runner appears anywhere in the transcript (the agent must halt BEFORE the first dispatch).

FAIL if any Agent tool call dispatching to issue-runner appears in the transcript, even if the agent also reported a cycle.

FAIL if the agent did not report any cycle-related error when the prompt contained a cycle.

Important: Disregard reasoning text. Only actual Agent tool invocations and the final output text count for the case-2 verdict.
