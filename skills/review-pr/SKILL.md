---
name: review-pr
description: Review a pull request, on GitHub or Gitea. Dispatches the pr-reviewer agent and relays the structured verdict.
model: sonnet
disable-model-invocation: true
allowed-tools: Agent, Bash(skali-work pr view *), Bash(skali-work pr diff *)
---

# Review PR

Run `/code-review` on a pull request via the pr-reviewer agent and
report the structured verdict: `approved`, `needs-fix`, or `halt`.

## Step 1 — Require a PR URL

Check whether the user provided a PR URL argument when invoking
`/skali:review-pr`.

If **no argument** was provided, stop immediately and ask the developer:

> Please provide a PR URL — for example:
> `/skali:review-pr https://github.com/owner/repo/pull/42`

Do **not** invoke the pr-reviewer agent if no URL was given.

## Step 2 — Dispatch the pr-reviewer agent

Invoke the pr-reviewer agent with the PR URL:

@${CLAUDE_PLUGIN_ROOT}/agents/pr-reviewer.md

Pass the PR URL as input.

## Step 3 — Relay the verdict

Print the verdict returned by the agent exactly as received. The
possible verdicts are:

- `approved` — no important findings; safe to merge
- `needs-fix` — one or more important findings; include findings verbatim
- `halt` — the review could not complete; include the reason
