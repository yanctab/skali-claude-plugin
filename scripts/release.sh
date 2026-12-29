#!/usr/bin/env bash
# The first step of a release: a pull request with the new version. The version
# is bumped from origin/main in a worktree of its own, so the checkout is left
# alone. After the merge: sync it to GitHub, merge it there, and then
# just release-tag <version>.
set -euo pipefail
cd "$(dirname "$0")/.."

plugin_json=".claude-plugin/plugin.json"

git fetch -q origin +refs/heads/main:refs/remotes/origin/main
current="$(git show "origin/main:$plugin_json" | jq -r '.version')"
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
branch="chore/release-v$new"
title="chore(release): bump version to v$new"
echo "Bumping $current -> $new"

tree="$(mktemp -d)"
trap 'git worktree remove --force "$tree"; git branch -qD "$branch"' EXIT
git worktree add -q --no-track -b "$branch" "$tree" origin/main

jq --arg v "$new" '.version = $v' "$tree/$plugin_json" > "$tree/$plugin_json.tmp"
mv "$tree/$plugin_json.tmp" "$tree/$plugin_json"

"$tree/scripts/lint.sh"
"$tree/scripts/test.sh"

git -C "$tree" add "$plugin_json"
git -C "$tree" commit -qm "$title"
git -C "$tree" push -q origin "HEAD:refs/heads/$branch"
echo "Version $new. After the merge, sync it to GitHub, merge it there, and set the tag with \`just release-tag $new\`." > "$tree/.git-release-body"
(cd "$tree" && bin/skali-work pr create --title "$title" --body-file .git-release-body) || {
    echo "The branch $branch is pushed, but the pull request was not opened: open it by hand."
    exit 1
}

echo ""
echo "After the merge: sync it to GitHub, merge it there, and then: just release-tag $new"
