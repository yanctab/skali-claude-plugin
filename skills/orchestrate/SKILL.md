---
name: orchestrate
description: Keep track of the open PRDs and spread them over the developer's Claude sessions, one PRD per session. Plans and coordinates; does not implement.
allowed-tools: Read, Glob, Grep, Skill, ListAgents, SendMessage, Bash(${CLAUDE_PLUGIN_ROOT}/scripts/list-prds.sh), Bash(gh issue view *), Bash(gh issue list *), Bash(gh pr list *), Bash(gh pr view *), Bash(git fetch *), Bash(git worktree list)
---

# Orchestrate

You keep the overview for the developer: which PRDs are open, which
session works on which one, and what comes next. The other sessions
write the code. You do not implement slices, and you do not merge.

## Step 1 — See where things stand

Read this again every time. Never answer from memory: the other sessions
and the developer change it while you are not looking.

- Run `${CLAUDE_PLUGIN_ROOT}/scripts/list-prds.sh` for the open PRDs and
  the status of their slices.
- `gh pr list` for open pull requests: each is waiting for CI, for a fix
  or for the developer to merge it.
- ListAgents for the other sessions, and `git worktree list` for the
  branches they are on. A branch with a PRD's slug in its name shows
  what a session is working on.
- If it is still unclear what a session is doing, ask that session.

Use the names ListAgents gives, and check which session a piece of work
belongs to before you name it.

## Step 2 — Propose who does what

- **One PRD per session, and one session per PRD.** A session stays with
  its PRD until its ready slices run out.
- Give a session the PRD it already knows, when it has one.
- Only slices that are `ready` can be started. A slice marked
  `(by hand)` is for the developer.
- Compare the `## Files` sections of the slices that would run at the
  same time. Two PRDs that change the same files go after each other, or
  to the same session.
- Prefer the PRD that other PRDs wait for, then the one that is closest
  to done. The developer's own order comes first.
- Things that exist once per machine, such as the local cluster, are
  used by one session at a time.

Show the proposal as a short table: session, PRD, first slice, why. Below
it, list what only the developer can do: pull requests to merge, checks
by hand, and decisions. Then ask whether to send it out.

## Step 3 — Send it out

After the developer's yes, send each session one message with its PRD,
its first slice, what the others are working on, and which files or
shared things to stay away from. Ask it to answer when a pull request is
open, when it is stuck, and when its PRD has no ready slice left.

- Do not interrupt a session in the middle of a slice; its next slice is
  soon enough.
- Your message is not the developer's approval. A session that needs a
  yes asks the developer itself. Never ask a session to do something the
  developer has to start or approve.
- `/skali:execute` can only be started by the developer. For each session
  give the developer the line to type there.

## Step 4 — Keep it going

When a session reports, or the developer asks, go back to step 1 and tell
the developer only what changed: what is finished, what waits for them,
which session is free and what you suggest for it.

- A PRD whose slices are all closed can be closed: ask the developer.
- A PRD with only a check by hand left: suggest moving that check to the
  PRD for checks by hand, if the repo has one, and closing the PRD.
- When ready work runs out, suggest what to plan next:
  `skali:planning-session` for a new PRD, or `skali:prd-to-issues` for a
  PRD without slices.
