---
name: prd-to-issues
description: Break a PRD into stories, as vertical tracer-bullet slices. Requires the PRD's number or URL as input.
model: opus
disable-model-invocation: true
allowed-tools: Read, Glob, Grep, Write, Agent, Bash
---

# PRD to Issues

Break a PRD that was filed by `/new-prd` into independently-grabbable
stories, each a vertical tracer-bullet slice through every
integration layer. Requires the PRD's number or URL as input: on GitHub an
issue (`12`), on Gitea a feature in the project's plan (its URL, or `F3`).

## Process

1. Require the number or URL of a PRD as argument. If none was
   supplied, stop and ask the developer for one. Do not synthesise a
   PRD inline.

2. Invoke the `issue-slicer` agent with the PRD issue reference. It
   fetches the issue, explores the codebase, and returns a proposed
   slice breakdown (numbered list; each slice shows title, HITL/AFK,
   blocked-by, user stories covered, layers touched, and `design copied` or
   `design needed` for a slice with a screen).

3. Present the breakdown and ask:
   - Does the granularity feel right? (too coarse / too fine)
   - Are the dependency relationships correct?
   - Should any slices be merged or split further?
   - Are the correct slices marked HITL vs AFK?
   - Which slices need design work? Say which slices have the design copied
     from the PRD. Name the ones marked `Design: needed`,
     each of which goes to a designer session before any worker, and ask the
     developer to confirm or remove the mark of each slice.

4. If the developer asks for revisions, re-invoke the agent with the
   prior breakdown and the revision notes; it returns an updated
   breakdown. Iterate until the developer explicitly approves. An approval
   that does not say what happens to the marks is not enough while a slice has
   one: ask.

5. On approval, invoke the agent with the approved breakdown to run
   the Enrich pass. It reads each slice's identified files and
   extracts the relevant existing function signatures, struct/enum
   definitions, and patterns — so the filed issues are self-sufficient
   for a smaller model to implement without further exploration.

6. Invoke the agent with the enriched breakdown to file the issues in
   dependency order. Only the marks that the developer confirmed are filed.
   Print the resulting issue URLs, one per line.
   The agent assigns the slices to the maintainer set on this machine;
   when it says that they were left unassigned, pass that on.
