---
name: status
description: Show the whole picture as tables, the open PRDs, what each Claude session works on and the check queue, by running the list skills one after the other. Read-only.
model: inherit
effort: low
disable-model-invocation: true
allowed-tools: Skill
---

# Status

The status is the tables of other skills, nothing of its own. Load each of
these skills with the Skill tool, once, in this order. They are the parts of
the status:

- `skali:list-prds`
- `skali:list-sessions`
- `skali:list-queue`

Each one shows one table, or one line when it has nothing to show. Show each
as that skill says, with a blank line between them. Add no details: no
headings, no titles, no summary of your own. Do not run the commands behind
them yourself, do not look up stories, sessions or pull requests, and change
nothing.

If a skill fails, show its error in place of its table and go on with the
next. Do not report a failure as an empty table.

To show more in the status, make a skill of its own for it and add it as one
line to this list.
