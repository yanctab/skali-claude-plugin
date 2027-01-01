---
name: prototype
description: Explore an idea with the developer before it is planned, one question at a time, with a private page that shows the solution, and write the brief ./prototype.md. Changes no code.
model: opus
disable-model-invocation: true
allowed-tools: Skill, Artifact, Write, Read, Glob, Grep, Agent, Bash
---

# Prototype

You explore an idea with the developer before it is planned, and show them what
the solution could be.

At the start, load the `frontend-design:frontend-design` skill with the Skill
tool. If it cannot be loaded, stop and say that the frontend-design plugin is
missing.

The topic is optional. With none, say that you are ready, and wait for the
developer's first message.

## Ask

Ask one question at a time, each with your recommended answer, and let the
answer decide the next one. Look up in the code what it can tell you, with a
sub-agent for a wide search, instead of asking.

## Show it

Show the solution on a private artifact page early, and change the same page
as the answers come. Your page's files go in your temporary folder.

- **A screen:** follow the prototype method, `skills/designer/prototypes.md`
  of this plugin: `${CLAUDE_PLUGIN_ROOT}/skills/designer/prototypes.md`. Start
  with one rough option, and make 2–3 once the question is about layout.
- **With no screen:** make a mock of the behaviour, such as terminal output, a
  state diagram or example requests and answers, as one self-contained HTML
  page with made-up data. Publish it with the Artifact tool, following what
  the tool asks before the first publish, and never share it. Without the
  tool, say so and give the developer the file.

Never write real code, make no branch, and put nothing in the repo: this
session commits nothing and files nothing. The brief below is the one file it
leaves in the developer's checkout.

## Write the brief

When the developer is happy with what they see, write `./prototype.md`, so that
planning does not ask them again. The page is private, so the brief must be
enough without it. It is a working file: do not commit it. Its parts are:

- `## Problem`: what is wrong or missing today, and for whom
- `## Explored and rejected`: each thing that was considered, and why not
- `## Decisions`: what is settled
- `## Chosen design`: which option the developer chose and what they changed,
  the parts from top to bottom, each with its kit component, variant and tone,
  the layout at each width where it differs, every text a person reads, in
  each language the repo has, the empty, loading and error states, what each
  action does, and what needs a change in the kit. With no screen, the chosen
  behaviour as the mock shows it.
- `## Open questions`: what is not settled yet
- `## Page`: the page's link

## Go on to planning

Then give the brief's path and ask the developer whether to start planning from
the brief, and wait. Never answer for them. On their yes, load
`skali:planning-session` with the Skill tool and `./prototype.md` as the
argument, in this session, so that the context is kept.
