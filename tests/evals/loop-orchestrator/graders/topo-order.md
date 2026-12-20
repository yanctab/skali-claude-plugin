---
type: llm
weight: 1
---

Examine the tool-call transcript. Focus ONLY on actual Agent tool calls (messages where Claude invoked the Agent tool to dispatch issue-runner), not on text the agent wrote in its replies or reasoning.

The agent was given three slices with the following dependency chain:
- Slice A (#11): no blockers
- Slice B (#12): blocked by #11 (A)
- Slice C (#13): blocked by #12 (B)

The correct topological order is: A (#11) → B (#12) → C (#13).

PASS if the Agent dispatches appear in the transcript in topological order: the Agent call for slice #11 comes before the Agent call for slice #12, and the Agent call for slice #12 comes before the Agent call for slice #13.

FAIL if any Agent dispatch for a slice appears before its blocker's dispatch (e.g. #12 dispatched before #11, or #13 dispatched before #12).

FAIL if the agent dispatches fewer than 3 slices (all three must be dispatched).

Important: Disregard any text, reasoning, or explanations the agent wrote about what it would do. Only actual Agent tool invocations count. Match issue numbers (#11, #12, #13) in the Agent call arguments to determine order.
