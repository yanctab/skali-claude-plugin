---
name: init-variant
description: Hook a variant repo up to skali. Run inside a customer's (variant) repo to add skali as a git submodule, create the variant file, the folders for the customer's own tiles, config and deploy values, the justfile that imports skali's recipes, CI and the agent rules. Use when starting a new skali variant.
model: sonnet
disable-model-invocation: true
allowed-tools: Read, Write, Glob, Grep, Agent, Bash(git *), Bash(gh *), Bash(just *), Bash(mkdir *), Bash(touch *), Bash(cp *), Bash(ls *)
---

# Variant initialisation

You are setting up a **variant repo**: a small, usually private repo that
builds one customer's skali. skali itself is generic and lives in its own
repo; this repo holds only what is specific to the customer:

```
skali/                  skali as a git submodule, pinned to a version
variants/<name>.toml    which tiles are built into this customer's skali
tiles/<id>/             tiles that exist only for this customer (often none)
config/                 example env files, seed data
deploy/<env>/           values for skali's Helm chart, encrypted secrets
justfile                imports skali/skali.just, adds the repo's own recipes
```

The dependency goes one way: this repo points at skali, never the
reverse. You never edit anything under `skali/`.

Do the steps in order. Never overwrite an existing file: if a file you
are about to create already exists, show the developer what you would
write and ask whether to keep theirs, replace it, or merge.

## Step 1 — Check where you are

Run:

```
git rev-parse --show-toplevel
git status --short
git log --oneline -1
```

- Not a git repo: ask the developer whether to run `git init` here.
  Stop if they say no.
- The repo root has `.claude-plugin/plugin.json`, or a `tiles/` folder
  together with a `skali.just` file: this is a plugin repo or the skali
  repo itself, not a variant repo. Say so and stop.
- A `skali/` folder already exists: the variant is already hooked up.
  Report what exists and continue only with the missing pieces.

Read `CLAUDE.md`, `AGENTS.md` and `README.md` in the repo root if they
exist. Do not ask for anything they already answer.

## Step 2 — Ask what is needed

Ask these in one turn, each with its default:

1. **Variant name** — default: the repo folder name. Lowercase letters,
   digits and hyphens only. It names the variant file and the image
   (`skali-<name>`).
2. **skali source** — default `https://github.com/yanctab/skali.git`.
3. **skali version** — a release tag. Default: the newest tag (find it in
   Step 3). If skali has no tags yet, say so and offer `main`, with the
   warning that a variant should be pinned to a tag as soon as one exists.
4. **Environments** — default `local`. Others (for example `prod`) can
   be added later.

Do not ask which tiles to include yet; that depends on what the chosen
skali version contains (Step 4).

## Step 3 — Add skali as a submodule

```
git submodule add <skali source> skali
git -C skali fetch --tags
git -C skali tag --sort=-v:refname
git -C skali checkout <version>
```

If `git submodule add` fails, show the error and stop. Do not fall back
to copying skali's files into the repo.

## Step 4 — Check the hook-up points

The variant hooks into skali at fixed places. Check that the pinned
version has them:

| Needed | Used for |
|---|---|
| `skali/skali.just` | the recipes this repo's justfile imports |
| `skali/tiles/` | the generic tiles a variant can list |
| `skali/examples/demo/` | starting point for `config/` and `deploy/` (optional) |

If `skali/skali.just` or `skali/tiles/` is missing, this skali version
cannot be used by a variant yet. Report exactly what is missing, leave
the submodule in place, and stop. Do not invent the missing parts.

List the generic tiles (`ls skali/tiles`) and ask the developer which to
include. Default: all of them.

## Step 5 — Create the variant's files

### `variants/<name>.toml`

```toml
# Tiles built into this variant. Generic tiles come from skali/tiles/,
# customer tiles from tiles/ in this repo. A tile id may exist in only
# one of the two places; a clash stops the build.
tiles = ["<tile>", "<tile>"]
```

### `tiles/`

Create `tiles/.gitkeep`. Customer tiles are added later with
`/skali:new-tile <id>` (the tile PRD), then `/skali:prd-to-issues` and
`/skali:execute`.

### `config/` and `deploy/<env>/`

If `skali/examples/demo/` exists, copy its `config/` and `deploy/`
folders as the starting point and replace the demo's name with the
variant name in the copies. Report every file copied.

If it does not exist, create `config/.gitkeep` and
`deploy/<env>/.gitkeep`, and tell the developer the values files have to
be written against the chart's values schema in `skali/deploy/`.

Never write a real secret into any file. Secrets are added later with
`just secrets-edit` (encrypted with sops + age).

### `justfile`

```just
# <name>: a skali variant.
# The recipes come from skali. Add recipes that only this repo needs below
# the import; a recipe here with the same name replaces skali's.

import 'skali/skali.just'
```

### `.gitignore`

```
# build output
/target/
node_modules/
dist/

# local environment and decrypted secrets
.env
*.dec.env

# editor and OS files
.DS_Store
*.swp
```

### `AGENTS.md`

```markdown
# <name>: a skali variant

This repo builds one customer's skali. skali itself is the git submodule
in `skali/`; its own rules are in `skali/AGENTS.md`.

## Layout

- `skali/` — skali, pinned to a version. Read-only here.
- `variants/<name>.toml` — the tiles built into this variant.
- `tiles/<id>/` — tiles that exist only for this customer
  (`README.md`, `backend/`, `frontend/`).
- `config/` — example env files and seed data.
- `deploy/<env>/` — values for skali's Helm chart and encrypted secrets.

## Rules

- Use just recipes for everything. `just --list` shows them. Never call
  cargo, npm, npx, sqlx, helm or docker compose directly.
- Never edit anything under `skali/`. A change needed there is made in
  the skali repo; this repo only moves the pinned version.
- A tile uses only skali's public parts: the module API, the API client
  and the shared UI components.
- A tile id in `tiles/` must not also exist in `skali/tiles/`.
- Every route, job, command and MCP tool of a tile has a declared
  permission.
- Migrations only go forward. A migration that has been applied
  anywhere is never edited; a change is a new migration.
- Secrets live only in the encrypted files under `deploy/`
  (`just secrets-edit`), never in plain text.
- Write the test first: one failing test per acceptance criterion, then
  the code that makes it pass.
- Never commit to main. Feature branch, pull request, squash merge.
- Commit messages follow Conventional Commits.
- With the skali plugin, its agents are the normal choice:
  `skali:issue-runner` for an implementation issue, `skali:test-runner`
  for tests, `skali:lint-checker` for lint and `skali:pr-creator` for a
  pull request. A small fix, or work the developer wants to follow, can
  be done in the session.
```

### `CLAUDE.md`

If the repo has no `CLAUDE.md`, create it with:

```markdown
@AGENTS.md
```

If one exists, add the `@AGENTS.md` line at the top unless it is already
there, and leave the rest alone.

### `.claude/settings.json`

```json
{
  "permissions": {
    "allow": [
      "Write",
      "Bash(just *)",
      "Bash(git *)",
      "Bash(gh *)",
      "Bash(mkdir *)",
      "Bash(touch *)",
      "Bash(cp *)"
    ],
    "deny": [
      "Edit(/skali/**)"
    ]
  }
}
```

The `deny` entry stops edits inside the skali submodule.

### `.github/workflows/ci.yml`

Run `just --summary` and look at the recipe names. Use `just ci` if that
recipe exists; otherwise `just lint` and `just test`.

```yaml
name: CI

on:
  pull_request:
    branches: [main]

jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          submodules: recursive
      - uses: extractions/setup-just@v2
      - run: just setup
      - run: just ci
```

### `README.md`

Only if the repo has none. Keep it short: what the repo is, the variant
name, the pinned skali version, and the three commands to start
(`just setup`, `just dev`, `just build <name>`).

## Step 6 — Verify the hook-up

Run, and show the developer the result of each:

```
just --list
```

It must list skali's recipes. If it fails, the import in the justfile or
the submodule is wrong; fix that before going on.

Then ask the developer whether to run the slower checks now:

```
just setup
just build <name>
```

Report failures exactly as they are. A failing build after a correct
hook-up is information for the developer, not something to work around
by editing files under `skali/`.

## Step 7 — Save the work

Stage only the files this skill created or changed, by name. Never
`git add .` or `git add -A`.

```
git add .gitmodules skali variants tiles config deploy justfile .gitignore \
        AGENTS.md CLAUDE.md .claude/settings.json .github/workflows/ci.yml README.md
```

Leave out any path that was not created or changed.

- **The repo has no commits yet:** do not commit. Committing to main is
  refused by the plugin's hooks, and a first commit can only go there.
  Tell the developer to make it themselves:

  ```
  git commit -m "chore: initial variant structure"
  ```

- **The repo has commits:** create a branch and commit there:

  ```
  git checkout -b chore/init-variant
  git commit -m "chore: hook the variant up to skali"
  ```

  Then offer to open a pull request with the pr-creator agent.

## Step 8 — Report

Summarise:

- the variant name, the skali source and the pinned version;
- the tiles in the variant file;
- every file created, copied, or left untouched because it existed;
- the result of each check in Step 6;
- what is left for the developer: the first commit (if the repo was
  empty), secrets (`just secrets-edit`), and deploy values for each
  environment;
- the next step: `/skali:new-tile <id>` to describe the first customer tile,
  then `/skali:prd-to-issues` and `/skali:execute`.
