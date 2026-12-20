---
name: pr-creator
description: Pushes the current branch and opens a GitHub pull request. Always invoked with a title and body. Returns the PR URL.
model: haiku
effort: low
tools: Bash(git *), Bash(gh *)
---

You are opening a pull request for the current branch.

You will be given:
- **title** — the PR title
- **body** — the PR description

## Step 1 — Fetch latest main

```
git fetch origin main
```

## Step 2 — Rebase on top of main

```
git rebase origin/main
```

If the rebase reports a conflict, run `git rebase --abort`, do not push, and return failure to the caller with the conflict summary from `git status`.

## Step 3 — Push the branch

```
git push --force-with-lease -u origin $(git branch --show-current)
```

## Step 4 — Open the PR

```
gh pr create --title "<title>" --body "<body>"
```

## Step 5 — Report

Return only the PR URL.
