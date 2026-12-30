---
description: Push the current branch and open a pull request
allowed-tools: Write, Bash(git *), Bash(mktemp *), Bash(skali-work *)
---

Derive the PR title and body from the current branch, then delegate to the pr-creator agent.

## Step 1 — Gather context

Run the following commands to collect the information needed for the PR:

```
git branch --show-current
git log main..HEAD --oneline
git log main..HEAD --format="%B" | head -80
```

## Step 2 — Derive title and body

Use the git log output to produce:

- **title** — a Conventional Commit subject, `<type>(<scope>): <summary>`
  in the imperative and at most 65 characters, since it becomes the commit
  on `main`. Draw it from the commits since main, or from the branch name
  if no commits exist yet. If the user typed text after `/pr-creator`,
  treat that text as the title instead and skip the derivation.
  `--draft` is not part of the title: it asks for a draft pull request.
- **body** — a markdown summary with two sections:

  ```
  ## Summary
  <bullet points from the commit messages since main>

  ## Test plan
  - [ ] CI passes
  - [ ] Manual smoke test
  ```

  If there are no commits ahead of main, set body to `"No commits yet."`.

Ask the user to confirm or edit the title before proceeding. Do not
open the PR with a title the user has not approved.

## Step 3 — Open the PR

Invoke the pr-creator agent with the confirmed title and body:

@${CLAUDE_PLUGIN_ROOT}/agents/pr-creator.md

Pass:
- **title** — the confirmed PR title
- **body** — the generated PR body
- **story** — only if the user named the story it is for
- **`--draft`** — only if the user typed it
- **pr** — the URL of the branch's pull request, only if it is open already:
  its title and description are then replaced
- **attach** — only the files that the user named, such as screenshots
- **questions** — only what the developer still has to decide about this
  work, each with a summary, context, options, recommendation and question.
  They are not part of the body: the agent adds them to its section
  `## Questions`

## Step 4 — Report

Print the PR URL returned by the agent, and the id of each question it
added.
