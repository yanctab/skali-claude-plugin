# Project Workflow Standards

## Universal Rule: Always Use just Recipes

Never call build tools directly (cargo, npm, npx, sqlx, helm, docker compose, etc).
Always use the repo's just recipes. `just --list` shows them, and
`just --dump --dump-format json` gives the same list for tools.

Every skali repo (skali itself and every variant repo) has these recipes:

- `just setup`    — install all tools and dependencies to work on the project
- `just dev`      — run the project locally for development
- `just build`    — build the project (`just build <variant>` in skali repos)
- `just lint`     — lint and format check
- `just test`     — run tests
- `just package`  — build images without releasing
- `just docs`     — generate documentation
- `just release`  — tag and trigger the release pipeline
- `just new-tile` — create a new tile folder

The recipes are the contract between Claude and the project. What is
behind each recipe is the project's concern, not Claude's. This keeps all
skills, agents and hooks working the same way in every repo.

Recipes are thin: each one calls the `skali` program or a script. Logic
goes in the program or the script, never in the recipe.

## just setup is a living recipe

`just setup` must always reflect the complete set of tools and system
dependencies needed to work on the project from a clean machine.

**Whenever a task introduces a new external tool, system package, or
toolchain component, update the `setup` recipe (or the script it calls) to
include it.**

This applies to: new language runtimes, CLI tools, system libraries,
compiler targets, code generators, or any other dependency that is not
installed by the project's own package manager (i.e. not `cargo add`,
`npm install`, etc.).

## skali boundary

- In a variant repo, never edit anything under `skali/` (the skali
  submodule). A needed change there is a change in the skali repo; the
  variant only moves the pinned version.
- A tile lives in `tiles/<id>/` and uses only skali's public parts: the
  module API, the API client and the shared UI components.
- Nothing in the skali repo may name a customer.

## Frontend work

Every change under `frontend/` or `tiles/*/frontend/` is designed with the
`frontend-design:frontend-design` skill and built from kit components and
theme role colours, never a hard-coded colour.

## Version Control

- Always use GitHub
- Never commit directly to main — always feature branches + PRs
- Branch naming: `<type>/<short-description>`

## Commit Format

Conventional Commits — no exceptions:

```
<type>(<scope>): <summary>

[optional body — explain why, not what]

[optional footer]
BREAKING CHANGE: <description>
```

Types: `feat`, `fix`, `docs`, `chore`, `refactor`, `test`, `ci`
Subject line: max 72 chars, imperative mood

## General Rules

- Never leave TODO comments in committed code
- Do not silently swallow errors
- Ask before making decisions outside the current task scope
