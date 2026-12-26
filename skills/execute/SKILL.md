---
name: execute
description: Implement a GitHub issue using test-driven development. For a single non-PRD slice, delegates to issue-runner. For a PRD:-titled issue, dispatches to loop-orchestrator which runs all filed slices serially. Requires a GitHub issue number or URL as input.
model: sonnet
disable-model-invocation: true
allowed-tools: Read, Write, Bash(just *), Bash(git *), Bash(gh *), Agent
---

# Execute

Implement one GitHub issue using test-driven development. Assumes the
project is already bootstrapped by `/init-project` (build, lint, test,
CI, and release pipelines working). Run `/prd-to-issues` first if you
want to break a PRD into slices before executing — but you can also
pass a `PRD:`-titled issue directly and `/execute` will dispatch to the
loop automatically.

Note: local `.md`-path PRD mode (pointing at a markdown file instead of
a GitHub issue URL) is out of scope for this skill; always pass a GitHub
issue URL or number.

## Process

1. Require a GitHub issue number or URL as argument. If none was
   supplied, stop and ask the developer for one.

**Step 1a — Title-based dispatch**

Fetch the issue title:

```
gh issue view <num-or-url> --json title --jq .title
```

- If the title begins with `PRD:`, this is a PRD issue. Derive
  `prd-slug` from the title: lowercase the entire title, replace
  every run of non-alphanumeric characters with a single hyphen,
  and strip any leading or trailing hyphens. Then invoke the
  `loop-orchestrator` agent with the PRD URL and `prd-slug` (and
  pass `--no-wait` if the developer supplied it). Skip steps 2–5
  and instead relay the orchestrator's final summary report to the
  developer.

- If the title does NOT begin with `PRD:`, fall through to step 2
  unchanged.

2. Invoke the `issue-runner` agent with the issue reference. The agent
   will:
   - Fetch the issue and reject it if it looks like a PRD (so `/execute`
     is never pointed at planning work directly in single-slice mode).
   - Create a branch, run the red-green-[refactor] loop per acceptance
     criterion, commit per cycle, and open a squash-merge PR.
   - Load the `frontend-design:frontend-design` skill itself before its
     first frontend edit. Frontend work is no reason to do the issue in
     this session.

   Do the issue in this session instead when the developer asks for
   that, or when it needs their choices along the way, for example a
   prototype.

   If the agent stops before the pull request is open, finish its branch
   with the same agents: `test-runner` for tests, `lint-checker` for lint
   and `pr-creator` for the pull request.

3. If the agent rejects the issue as a PRD, relay its message to the
   developer (suggesting `/prd-to-issues` on the PRD) and stop.

4. Otherwise print the agent's report: branch name, commits made,
   final test and lint status, and the PR URL.

5. Remind the developer to review and **squash-merge** the PR (per the
   repo's merge convention). Do not wait for or act on the merge — a
   separate `/execute` invocation handles the next issue.
