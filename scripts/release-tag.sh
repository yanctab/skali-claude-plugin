#!/usr/bin/env bash
# The last step of a release: the tag on the commit that brought the version to
# main, where it is released: "releases" in .skali.json, or else origin. It never
# reads the checkout. The tag starts the release workflow on GitHub.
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

remote=origin where=origin/main
releases="$(jq -r '.releases // empty' .skali.json 2> /dev/null || true)"
if [[ -n "$releases" ]]; then
    remote="git@github.com:${releases#https://github.com/}.git" where="main on GitHub"
fi
main=refs/released/main
git fetch -q --no-tags "$remote" "+refs/heads/main:$main"

version_at() {
    git show "$1:$plugin_json" | jq -r '.version'
}

merged="$(version_at "$main")"
if [[ "$merged" != "$version" ]]; then
    echo "Refused: $where has version $merged, not $version. The pull request of the release has to be merged there first."
    exit 1
fi

there="$(git ls-remote --tags "$remote" "refs/tags/$tag")"
if [[ -n "$there" ]] || git rev-parse -q --verify "refs/tags/$tag" > /dev/null; then
    echo "Refused: the tag $tag exists."
    exit 1
fi

# the oldest of the newest commits on main that have the version: later
# changes on main are not part of the release
commit=""
while read -r candidate; do
    [[ "$(version_at "$candidate")" == "$version" ]] || break
    commit="$candidate"
done < <(git rev-list --first-parent "$main")

git tag -a "$tag" -m "Release $tag" "$commit"
if ! git push -q "$remote" "refs/tags/$tag"; then
    git tag -d "$tag"
    exit 1
fi

echo "Tagged $commit as $tag on $where."
echo "If the plugin is listed in a marketplace, update its entry to ref $tag."
