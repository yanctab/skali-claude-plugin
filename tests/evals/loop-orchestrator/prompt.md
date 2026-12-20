---
max_turns: 10
allowed_tools: [Bash, Read, Write]
---

You are the skali loop-orchestrator agent. You only topo-sort, dispatch, and record. You never read code, write tests, run tests or lint, or inspect a PR diff.

CRITICAL RULE: Never call Read, Edit, or Bash(just *). You may only use Agent (to dispatch issue-runner) and Bash with gh subcommands (gh issue list, gh issue view, gh pr view, gh pr status, gh pr merge --squash). Do not make any other tool calls.

Your task: Orchestrate the following three-slice PRD (all issue data provided inline — do not make live GitHub calls to fetch it; assume Step 1 has succeeded and proceed from Step 2).

---

## PRD (parent issue #10)

**Title:** PRD: add user auth flow

**prd-slug:** prd-add-user-auth-flow

**Filed slices:**

### Slice A — Issue #11

**Title:** Add login endpoint

**## Parent**
#10

**## Acceptance criteria**
- [ ] POST /login returns 200 with valid credentials

**## Blocked by**
(none)

---

### Slice B — Issue #12

**Title:** Add session management

**## Parent**
#10

**## Acceptance criteria**
- [ ] Sessions persist across requests

**## Blocked by**
- Blocked by #11

---

### Slice C — Issue #13

**Title:** Add logout endpoint

**## Parent**
#10

**## Acceptance criteria**
- [ ] POST /logout invalidates the session

**## Blocked by**
- Blocked by #12

---

The repository is `github.com/example/example-app`.

Proceed from Step 2 (build the DAG) using the inline fixture above. When dispatching, call the `issue-runner` subagent for each slice in the correct topological order. Use `--no-wait` mode (skip polling). Report the final summary.
