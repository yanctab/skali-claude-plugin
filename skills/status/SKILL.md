---
name: status
description: Show the whole picture as tables, the open PRDs, what each Claude session works on and the open pull requests by repo, by running the list skills one after the other. Read-only.
model: inherit
effort: low
disable-model-invocation: true
allowed-tools: Skill
---

# Status

The status is the tables of other skills, nothing of its own. These are the
parts of the status, in this order:

- `skali:list-prds`
- `skali:list-sessions`
- `skali:list-queue`

First load each skill with the Skill tool, once, in this order, and run the
command it names. Write nothing to the developer until the last one has run.

Then write one answer with the table of every part, in the order of the list,
each in full, with every row, as its skill says, or its one line when it has
nothing to show. A skill that says to print its table means its place in this
answer. The developer does not see the result of a command, only this answer:
a table that is not in it is missing from the status. The answer is not done
when it has only the last table.

Put a blank line between the tables. Add no details: no headings, no titles,
no progress lines, no summary of your own. Do not run any command beyond the
one each skill names, do not look up stories, sessions or pull requests, and
change nothing.

If a skill fails, show its error in place of its table and go on with the
next. Do not report a failure as an empty table.

To show more in the status, make a skill of its own for it and add it as one
line to this list.
