#!/usr/bin/env bash
# Interactive release: bump the version in plugin.json, run lint and test,
# commit, tag and push.
set -euo pipefail
cd "$(dirname "$0")/.."

plugin_json=".claude-plugin/plugin.json"
current="$(jq -r '.version' "$plugin_json")"
IFS=. read -r major minor patch <<< "$current"

echo "Current version: $current"
read -r -p "Bump (major/minor/patch)? [patch]: " bump
bump="${bump:-patch}"

case "$bump" in
    major) major=$((major + 1)); minor=0; patch=0 ;;
    minor) minor=$((minor + 1)); patch=0 ;;
    patch) patch=$((patch + 1)) ;;
    *) echo "Unknown bump type: $bump (use major, minor, or patch)"; exit 1 ;;
esac

new="$major.$minor.$patch"
echo "Bumping $current -> $new"

jq --arg v "$new" '.version = $v' "$plugin_json" > "$plugin_json.tmp"
mv "$plugin_json.tmp" "$plugin_json"

scripts/lint.sh
scripts/test.sh

git add "$plugin_json"
git commit -m "chore(release): bump version to v$new"
git tag -a "v$new" -m "Release v$new"
git push origin HEAD
git push origin "v$new"

echo ""
echo "Released v$new"
echo "If the plugin is listed in a marketplace, update its entry to ref v$new."
