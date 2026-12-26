---
name: planning-session
description: Interview the user relentlessly about a plan or design until reaching shared understanding, resolving each branch of the decision tree. Use when user wants to stress-test a plan, get grilled on their design, or mentions "grill me" or start a "planning-session".
model: opus
disable-model-invocation: true
allowed-tools: Read, Glob, Grep, Write, Agent, Bash, Skill
---

Interview the user relentlessly about every aspect of the plan until reaching a shared understanding. Walk down each branch of the design tree, resolving dependencies between decisions one-by-one. For each question, provide your recommended answer.

Ask the questions one at a time.

If a question can be answered by exploring the codebase, explore the codebase instead of asking.

Once all branches are resolved, write `./prd.md` containing the final solution. Use `.claude/prd-template.md` as the structure — `/new-prd` will reject the file if any required section is missing. Mark each piece of work that touches UI with "Frontend: uses the frontend-design skill and the kit catalogue".

Then invoke the `skali:new-prd` skill yourself with the Skill tool, in file-mode by passing `./prd.md` as the argument. Do not ask the developer to type the command.

When the issue is filed, give its URL and go straight on: invoke the `skali:prd-to-issues` skill with the Skill tool and the new issue's number. It shows the developer the proposed slices and files them only after the developer approves. If filing the PRD failed, stop and say why.
