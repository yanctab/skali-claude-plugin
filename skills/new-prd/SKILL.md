---
name: new-prd
description: Capture a feature as a PRD and file it as a feature. Synthesises from the current conversation and the codebase — does not interview.
model: opus
disable-model-invocation: true
allowed-tools: Read, Glob, Grep, Write, Agent, Bash
---

# New PRD

Capture a feature idea as a PRD and file it, as an issue on GitHub or in
the project's plan on Gitea.
Synthesise from the current conversation and the codebase — do NOT
interview the developer. No code changes.

## Step 1 — Detect mode

Check if the user provided an argument when invoking `/new-prd`:

- If **no argument** was provided: proceed to **synthesis-mode** (Step 3.1)
- If an argument **ends with `.md`**: attempt **file-mode** (Step 2.1)
- If an argument was provided **but does not end with `.md`**: treat it as a feature title and proceed to **synthesis-mode** (Step 3.1)

## File-mode (when argument is a `.md` file path)

**Important:** File-mode reads and validates the PRD directly from the file.
Do NOT invoke the `prd-researcher` agent in file-mode — only validate,
extract, and file.

### Step 2.1 — Read the file

Use the Read tool to load the entire file content from the provided path.

### Step 2.2 — Validate required sections

Check that the file contains all eight required section headings (case-sensitive, must be exact):

- `## Problem Statement`
- `## Solution`
- `## User Stories`
- `## Implementation Decisions`
- `## Testing Decisions`
- `## Test plan`
- `## Out of Scope`
- `## Further Notes`

`## Chosen design` is optional: a PRD has it only when a design was chosen.
See `.claude/prd-template.md` for what each section holds.

If any section is missing:
- List the missing sections to the user
- Halt without filing the issue

If all sections are present, proceed to Step 2.3.

### Step 2.3 — Extract the H1 title

Search the file for the first line matching the pattern `# <title>` (a single hash followed by a space and text).

If found, extract the title text (the part after `# `).

If not found, report "Error: no H1 heading found in file" and halt without filing.

### Step 2.4 — File the feature

Execute the command:
```
skali-work feature create --title "<extracted-title>" --body-file <absolute-path-to-file>
```

Use the absolute path to the file. Capture the command output. The program
files it where the repo keeps its features: an issue on GitHub, a milestone
of the project's plan on Gitea.

### Step 2.5 — Report result

The command prints the URL of the feature. Print only this URL, followed by
the note when the program says that it was left unassigned.

## Synthesis-mode (when no argument or argument is not a `.md` file)

### Step 3.1 — Infer feature title

If no explicit title was provided as an argument, use the current
conversation context to infer a clear, concise feature title.

If an argument was provided but it's not a file path, treat it as the
feature title.

### Step 3.2 — Invoke prd-researcher (first pass)

Call the `prd-researcher` agent with the feature title, passing the
current conversation context. The agent returns a module sketch.

### Step 3.3 — Ask confirmation questions

Relay the sketch to the developer and ask, in one turn:
- Do these modules match your expectations?
- Which modules do you want tests written for?

### Step 3.4 — Invoke prd-researcher (second pass)

Call the `prd-researcher` agent again with:
- The feature title
- The module sketch
- The developer's answers to the two questions

The agent writes the full PRD and files it, returning
its URL.

### Step 3.5 — Report result

Print the returned URL, and pass on a note that the feature was left
unassigned.
