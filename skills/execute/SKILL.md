---
name: execute
description: Implement a story using test-driven development. For a single non-PRD slice, delegates to issue-runner. For a PRD, dispatches to loop-orchestrator which runs all filed slices serially. Requires its number or URL as input.
model: sonnet
disable-model-invocation: true
allowed-tools: Read, Write, Bash(just *), Bash(git *), Bash(gh *), Bash(skali-work *), Bash(skali-wait-for-merge *), Agent, SendMessage
---

# Execute

Implement one story using test-driven development. Assumes the
project is already bootstrapped by `/init-project` (build, lint, test,
CI, and release pipelines working). Run `/prd-to-issues` first if you
want to break a PRD into slices before executing — but you can also
pass a PRD directly and `/execute` will dispatch to the
loop automatically.

Note: local `.md`-path PRD mode (pointing at a markdown file instead of
its URL) is out of scope for this skill; always pass a URL or number. On
GitHub both are issues. On Gitea a story is an issue in the project's plan
(`12`) and a PRD is a feature there (its URL, or `F3`).

## Process

1. Require the number or URL of a story or PRD as argument. If none was
   supplied, stop and ask the developer for one.

   `--draft` (optional) opens every pull request as a draft. A session
   that works for an orchestrating session gets it; do not add it yourself.

**Step 1a — Title-based dispatch**

Ask what it is. The answer is `feature` or `story`, and the title:

```
skali-work kind <num-or-url>
```

- If it is a `feature`, it is a PRD. Derive
  `prd-slug` from the title: lowercase the entire title, replace
  every run of non-alphanumeric characters with a single hyphen,
  and strip any leading or trailing hyphens. Then invoke the
  `loop-orchestrator` agent with the PRD URL and `prd-slug` (and
  pass `--no-wait` only if the developer supplied it). Pass `--draft` on
  to it, every time you invoke it, when you were given it. Skip steps 2–5,
  relay the agent's summary to the developer, and go on by its last
  line:

  - `Waiting for merge: <url>`: ask the developer to review and
    squash-merge it. Then run `skali-wait-for-merge <url>` with
    `run_in_background`. When it ends with `merged`, invoke the
    `loop-orchestrator` agent again for the same PRD: it reads the state
    again and takes the next slice. When it ends in another way,
    tell the developer and stop.
    With `--draft`, do not ask the developer to merge: the orchestrating
    session tells them when CI is green and nothing is open. Wait for the merge in the
    same way.
  - `Waiting for answers: #<n> <ids>, ...`: no pull request waits for a merge,
    and the slices named stopped with questions. Do as step 3a says.
  - `Nothing ready` or `Loop complete`: say what the open slices wait
    for, or that the PRD can be closed, and stop.

  A report has the line `Waiting for answers: #<n> <ids>, ...` when slices
  stopped with questions, also when it is not the last line. Then do step 3a
  for each slice it names. When the last line is `Waiting for merge`, start the
  wait for the merge before you end your turn: invoke the agent again after
  the merge, or when the questions of a slice are answered, whichever is first.

  When another session orchestrates, also send it a short message when a
  slice's pull request is open, when it is merged, when you are stuck,
  and when you stop.

- If it is a `story`, fall through to step 2
  unchanged.

2. A branch that the orchestrating session hands over to you to finish,
   continue as your own: pass the branch and the link of its draft on to
   `issue-runner`. Otherwise never touch the branches of another session.

   Invoke the `issue-runner` agent with the issue reference. Pass
   `--draft` on to it when you were given it, and to `pr-creator` below.
   The agent will:
   - Fetch the issue and reject it if it looks like a PRD (so `/execute`
     is never pointed at planning work directly in single-slice mode).
   - Create a branch, run the red-green-[refactor] loop per acceptance
     criterion, commit per cycle, and open a squash-merge PR.
   - Load the `frontend-design:frontend-design` skill itself before its
     first frontend edit. Frontend work goes to it like any other issue.

   If the agent stops before the pull request is open, finish its branch
   with the same agents: `test-runner` for tests, `lint-checker` for lint
   and `pr-creator` for the pull request. A stop with questions is not such a
   stop: go to step 3a.

3. If the agent rejects the issue as a PRD, relay its message to the
   developer (suggesting `/prd-to-issues` on the PRD) and stop.

3a. If the agent stopped with questions, it built nothing for that story. Do
   not finish its branch or open a pull request. Say the ids, with the summary of each. When
   another session orchestrates, send the orchestrating session a short message
   with the ids. Then end your turn and wait until they are answered. An answer
   that the developer gives in this session, record with `skali-work question
   answer <story URL> Q<n> --body-file <file>`, in their own words. Once
   `skali-work story view` shows each question of a story as `(answered)`,
   invoke the agent again in the same way, `issue-runner` for a story and
   `loop-orchestrator` for a PRD: it builds on the answers.

4. Otherwise print the agent's report: branch name, commits made,
   final test and lint status, and the PR URL.

5. Remind the developer to review and **squash-merge** the PR (per the
   repo's merge convention); with `--draft`, say instead that it is a
   draft until the orchestrating session marks it ready. Do not act on the merge — a
   separate `/execute` invocation handles the next issue. When
   `skali-work where` says `gitea`, run `skali-wait-for-merge <url>` with
   `run_in_background`: after the merge it moves the story to "To test".
