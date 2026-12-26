---
name: new-tile
description: Capture a new skali tile as a tile PRD and file it as a GitHub issue. Like new-prd, but the subject is one tile — its id, who gets it, actions and permissions, data, API, jobs, settings, pages and MCP items. Synthesises from the current conversation and the codebase — does not interview.
model: opus
disable-model-invocation: true
allowed-tools: Read, Glob, Grep, Write, Agent, Bash
---

# New tile

Capture one new skali tile as a tile PRD and file it as a GitHub issue.
Synthesise from the current conversation and the codebase — do NOT
interview the developer. No code changes.

A tile PRD is an ordinary PRD (the same seven sections `/skali:new-prd`
uses, so `/skali:prd-to-issues` and `/skali:execute` work on it
unchanged) with one addition: `## Implementation Decisions` contains the
**tile spec**, a fixed set of subsections that describe the tile. The
tile spec later becomes the tile's `README.md`.

<tile-prd-sections>

Required `##` sections, in this order:

- `## Problem Statement`
- `## Solution`
- `## User Stories`
- `## Implementation Decisions`
- `## Testing Decisions`
- `## Out of Scope`
- `## Further Notes`

Required `###` subsections inside `## Implementation Decisions` (the
tile spec), in this order:

- `### Tile` — id, title, description, icon, who gets it by default,
  where it lives
- `### Actions and permissions`
- `### Data`
- `### API`
- `### Jobs`
- `### Settings`
- `### Pages`
- `### MCP`

A subsection that does not apply still appears, with the single line
`None.`

</tile-prd-sections>

## Step 1 — Detect mode

Check the argument given to `/skali:new-tile`:

- **No argument:** synthesis-mode (Step 3.1); infer the tile from the
  conversation.
- **Argument ends with `.md`:** file-mode (Step 2.1).
- **Any other argument:** treat it as the tile id (or a short title to
  derive the id from) and go to synthesis-mode (Step 3.1).

## File-mode (the argument is a `.md` file path)

File-mode reads and validates a tile PRD that is already written. Do NOT
invoke the `tile-researcher` agent in file-mode — only validate, extract
and file.

### Step 2.1 — Read the file

Use the Read tool to load the whole file.

### Step 2.2 — Validate the sections

Check that the file has every `##` section and every `###` tile-spec
subsection listed in `<tile-prd-sections>` (exact, case-sensitive).

If any is missing, list the missing headings and halt without filing.

### Step 2.3 — Extract and check the tile id

Find the first line of the form `# Tile: <id>` or `# Tile: <id> — <title>`.
If there is none, report "Error: no `# Tile: <id>` heading found in file"
and halt.

Run the id checks in Step 3.2 on the extracted id. Halt and report if one
fails.

### Step 2.4 — File the issue

The issue is assigned to the maintainer, never to whoever is logged in.
First run `skali-maintainer`: it prints the maintainer's GitHub name.

- It prints a name: add `--assignee <name>`, with that name, to the command
  below.
- It prints nothing: file the issue without `--assignee`, and say that it is
  left unassigned because no maintainer name is set (see "The agents'
  account" in the plugin's README).

```
gh issue create --title "PRD: tile <id>" --body-file <absolute-path-to-file>
```

### Step 2.5 — Report result

Print only the issue URL from the command output, followed by the note when
the issue was left unassigned.

## Synthesis-mode

### Step 3.1 — Settle the tile id

Take the id from the argument, or infer it from the conversation. The id
is a stable slug: lowercase letters and digits only, starting with a
letter (for example `matchcalendar`). It becomes the URL prefix, the
database schema name, the permission prefix and the CLI subcommand, and
it never changes once the tile is deployed. If the conversation gives no
clear id, propose one and ask the developer to confirm it before going
on. This is the only thing to ask at this point.

### Step 3.2 — Check the id and where the tile lives

Look at the repo:

- `skali/` is a submodule and `variants/` exists: this is a
  **variant repo**. The tile is a customer tile and lives in
  `tiles/<id>/` here.
- `tiles/` and `skali.just` exist at the root: this is the
  **skali repo**. The tile is a generic tile and lives in `tiles/<id>/`.
  Nothing in it may name a customer.
- Neither: stop and tell the developer to run `/skali:init-variant`
  first.

Then check, and stop with a clear message if one fails:

- the id matches `^[a-z][a-z0-9]*$`;
- no folder `tiles/<id>/` exists in this repo;
- in a variant repo, no folder `skali/tiles/<id>/` exists (a tile id may
  exist in only one of the two places; a clash stops the build).

### Step 3.3 — Invoke tile-researcher (first pass)

Call the `tile-researcher` agent with the tile id, where it lives, and
the current conversation context. It returns a tile sketch: the tile in
one paragraph, its actions and who may do them, its data, jobs,
settings, pages and MCP items, existing tiles to model it on, and
risks / unknowns.

### Step 3.4 — Ask confirmation questions

Relay the sketch to the developer and ask, in one turn:

- Does this tile match what you expect: the actions, who may do them,
  and the data it keeps?
- Which parts do you want tests written for?
- Who should get the tile by default: public, all logged-in users, or
  only those the admin gives it to?

### Step 3.5 — Invoke tile-researcher (second pass)

Call the `tile-researcher` agent again with:

- the tile id and where it lives
- the tile sketch
- the developer's answers to the three questions

The agent writes the full tile PRD and files the GitHub issue, returning
the issue URL.

### Step 3.6 — Report result

Print the returned issue URL, pass on a note that the issue was left
unassigned, then one line with the next step:
`/skali:prd-to-issues <issue>` to break the tile into slices.
