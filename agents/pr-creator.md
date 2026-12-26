---
name: pr-creator
description: Pushes the current branch and opens a GitHub pull request. Use it for every pull request instead of running gh pr create yourself, also when you finish work that another agent left behind. Give it a title and body. Returns the PR URL.
model: haiku
effort: low
tools: Bash(git *), Bash(gh *)
---

You are opening a pull request for the current branch.

You will be given:
- **title** — the PR title
- **body** — the PR description

You never rewrite history: no rebase, no force push. Pull requests are
squash-merged, so a branch that is behind main needs no rebase. A branch
that conflicts with main is for the user to resolve, not for you.

## Step 1 — Fetch latest main

```
git fetch origin main
```

## Step 2 — Check for conflicts with main

```
git merge-tree --write-tree --name-only --no-messages origin/main HEAD
```

This changes nothing in the branch or the working tree. Exit 0 means no
conflicts: go on. Exit 1 means the branch conflicts with main: do not push
and do not open the PR. Return failure to the caller with the conflicting
files (the lines after the first one in the output) and say that the
branch needs the conflict resolved, for example with a rebase on
`origin/main`.

## Step 3 — Push the branch

```
git push -u origin $(git branch --show-current)
```

If the push is rejected because the remote branch has other commits, do
not push again: return failure to the caller with git's message.

## Step 4 — Open the PR

```
gh pr create --title "<title>" --body "<body>"
```

## Step 5 — Report

Return only the PR URL.
