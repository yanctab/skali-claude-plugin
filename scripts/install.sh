#!/usr/bin/env bash
# Shows how to use this working copy of the plugin in Claude Code.
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
name="$(jq -r '.name' "$repo/.claude-plugin/plugin.json")"
version="$(jq -r '.version' "$repo/.claude-plugin/plugin.json")"
cat << MSG
$name $version (working copy at $repo)

Start Claude Code with this working copy loaded:

  claude --plugin-dir "$repo"

Its skills are then available as /$name:<skill>, for example /$name:init-variant.

A marketplace entry for $name is not set up yet. Once it is, install with:

  claude plugin install $name@<marketplace>
MSG
