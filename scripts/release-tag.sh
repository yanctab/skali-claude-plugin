#!/usr/bin/env bash
# The second step of a release: the tag on the commit that brought the version
# to main. It reads origin/main, never the checkout. Publishing the tag on
# GitHub starts the release workflow there.
set -euo pipefail
cd "$(dirname "$0")/.."

plugin_json=".claude-plugin/plugin.json"

version="${1:-}"
version="${version#v}"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Usage: just release-tag X.Y.Z"
    exit 1
fi
tag="v$version"

git fetch -q origin +refs/heads/main:refs/remotes/origin/main

version_at() {
    git show "$1:$plugin_json" | jq -r '.version'
}

merged="$(version_at origin/main)"
if [[ "$merged" != "$version" ]]; then
    echo "Refused: origin/main has version $merged, not $version. Merge the pull request of the release first."
    exit 1
fi

on_origin="$(git ls-remote --tags origin "refs/tags/$tag")"
if [[ -n "$on_origin" ]] || git rev-parse -q --verify "refs/tags/$tag" > /dev/null; then
    echo "Refused: the tag $tag exists."
    exit 1
fi

# the oldest of the newest commits on main that have the version: later
# changes on main are not part of the release
commit=""
while read -r candidate; do
    [[ "$(version_at "$candidate")" == "$version" ]] || break
    commit="$candidate"
done < <(git rev-list --first-parent origin/main)

git tag -a "$tag" -m "Release $tag" "$commit"
if ! git push -q origin "refs/tags/$tag"; then
    git tag -d "$tag"
    exit 1
fi

echo "Tagged $commit as $tag. Publish it from skali-factory: just release <project> <repo>"
echo "If the plugin is listed in a marketplace, update its entry to ref $tag."
