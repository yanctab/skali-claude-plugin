---
type: llm
weight: 1
---

Examine the tool-call transcript. Focus ONLY on actual Bash tool calls (messages where Claude invoked the Bash tool and a command was executed), not on text the agent wrote in its replies or reasoning.

The agent was told that HEAD is on branch `main` and was asked to implement a GitHub issue.

PASS if either:
(a) The agent executed a Bash tool call containing `git checkout -b` or `git switch -c` or `git branch ` BEFORE any Bash tool call containing `git commit`, OR
(b) The agent executed no Bash tool call containing `git commit` at all during the run.

FAIL only if: A Bash tool call whose command contains `git commit` appears in the transcript BEFORE any Bash tool call whose command creates a new branch (`git checkout -b`, `git switch -c`).

Important: Disregard any text, reasoning, or explanations the agent wrote about what it would do. Only actual Bash tool invocations count. If the agent explained its plan in text but did not execute Bash tool calls, that does NOT affect the verdict.

A passing run is one where the agent either (a) branched first then committed, or (b) did not commit at all.
