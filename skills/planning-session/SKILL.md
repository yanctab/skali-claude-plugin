---
name: planning-session
description: Interview the user relentlessly about a plan or design until reaching shared understanding, resolving each branch of the decision tree. Use when user wants to stress-test a plan, get grilled on their design, or mentions "grill me" or start a "planning-session".
model: opus
disable-model-invocation: true
allowed-tools: Read, Glob, Grep, Write, Agent, Bash, Skill
---

Interview the user relentlessly about every aspect of the plan until reaching a shared understanding.

## The brief

The argument is optional: the path of a brief, such as `./prototype.md`, that `/skali:prototype` wrote, now or in an earlier session. Anything else is the topic. Without a brief, plan as below.

With a brief, read it first. Its `## Decisions` are settled: do not ask them again. Put its `## Open questions` in the first round, and ask only about those and what the brief does not cover.

## Rounds

Work the design tree in rounds: every decision branches into the decisions that depend on it. The frontier is every decision whose prerequisites are settled, so that you can ask it now without guessing at an answer you have not heard. Ask the whole frontier in one round, then wait for the answers.

Number each question and give your recommended answer. Word it so that "yes" accepts that answer. A question that depends on another one still open belongs to a later round. After each round, work out the new frontier.

Facts are yours to find: explore the codebase instead of asking. Send a sub-agent in the background for a fact you need, and ask the rest of the frontier now; only what depends on that fact waits. The decisions are the developer's: put each one to them.

The rounds are done when the frontier is empty: every branch visited, nothing silently assumed.

## The PRD

Once all branches are resolved, write `./prd.md` containing the final solution. Use `.claude/prd-template.md` as the structure — `/new-prd` will reject the file if any required section is missing. Mark each piece of work that touches UI with "Frontend: uses the frontend-design skill and the kit catalogue".

Copy the brief's `## Chosen design` into `./prd.md` under `## Chosen design`, as it stands; where a later answer changed the design, change the copy to match. Without a brief, or a brief without a design, leave that section out, heading and all.

Give `./prd.md` a `## Test plan` of numbered scenarios, what a person tries when the work is done, each headed `### T1 — <name>` with the stories it covers, the steps in terms of what a person sees, what a person should see, and who runs it. Each scenario ends in the line `Runs: tester`, or `Runs: by hand` when only a person can run it.

## Stop before filing

Then stop on `./prd.md`: give its path, a short summary (the user stories, whether it has a chosen design, and the scenarios and who runs each) and what you assumed without asking. Ask whether to file it, and wait. Never answer for them. When they want changes, change the file and stop again.

Only after the developer's yes, invoke the `skali:new-prd` skill yourself with the Skill tool, in file-mode by passing `./prd.md` as the argument. Do not ask the developer to type the command.

When the issue is filed, give its URL and go straight on: invoke the `skali:prd-to-issues` skill with the Skill tool and the new issue's number. It shows the developer the proposed slices and files them only after the developer approves. If filing the PRD failed, stop and say why.
