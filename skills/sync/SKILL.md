---
name: sync
description: Bring the work of a finished PRD, or the main of a repo, from Gitea to GitHub, as a pull request that the developer merges there. Only the session that orchestrates does it; another one gives the developer the commands. Use when a PRD is finished or the developer asks to sync to GitHub.
model: sonnet
allowed-tools: Read, Bash(skali-work where), Bash(skali-work feature list), Bash(skali-work feature stories *), Bash(git submodule status), Bash(just --justfile * sync *)
---

# Sync to GitHub

The work is on Gitea. `just sync` in skali-factory brings what is new on `main` to
GitHub, as a pull request there, and the developer merges it. It works with the
developer's login, so on GitHub it is they who opened it. Never push to GitHub, use `gh`, or look for another way.

Only the session that orchestrates runs it. When you are another one, do steps
1 and 2, and give the developer the command for a terminal of their own, in the
folder of skali-factory: `just sync <project> <repo>`. It shows what is new and asks.

A sync is not a release. How a repo makes a version, and when, is up to that
repo: never start one.

## Step 1 — Know what to sync

`skali-work where` prints the service and the repo, such as
`gitea skali/app`: `skali` is the project. On GitHub there is nothing to sync:
say so and stop.

- **A PRD** (`F3`): `skali-work feature stories F3`. Its repos are the values
  of `repo`. When a story is not `done`, name it, and ask whether to sync
  anyway.
- **A repo:** that one.
- **Nothing given:** `skali-work feature list`, and ask which PRD or repo.

A sync takes all of `main`, so also the merged work of PRDs that are not
finished. Say so.

## Step 2 — Put them in order

A repo that another one holds as a submodule goes first. In a clone of the one
that holds it, `git submodule status` shows the commit it uses: newer work
comes along only when a pull request there has moved that commit. Say so when
that is still to be done. `just sync` checks the order too.

## Step 3 — Open the pull request

skali-factory is usually the folder next to this repo. When it is not there,
ask the developer where it is. For each repo, in that order, run in the
background, since it waits for the checks on GitHub:

```
just --justfile <skali-factory>/justfile sync <project> <repo> --open
```

It opens one pull request with everything that GitHub does not have yet, or
adds to the one that is open. Nothing goes to `main` there.

- **It is ready to be merged:** give the developer the link, and say whether
  checks ran and passed, or that the repo has none. They merge it on GitHub, in
  the way of that repo. Do not merge it, and do not ask whether you may.
- **It has everything already:** go on with the next repo.
- **The checks did not pass:** tell the developer, with the link. The fix is a
  pull request on Gitea like any other: give it to the session that wrote the
  code. After its merge, run the same command again.
- **It says that the developer does it in a terminal:** give them the command
  it prints.
- **It says that GitHub has changes that are not here:** somebody changed
  something there. Tell the developer; the change has to come to Gitea first.
- **Anything else it refuses:** show what it says and stop. Do not work around
  it.

The first line of the pull request says which commit of Gitea it brings. The
next sync reads it: nobody should edit it.
