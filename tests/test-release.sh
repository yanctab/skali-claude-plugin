#!/bin/bash

# The two steps of a release, through the just recipes, on a copy of the repo
# whose origin is a local bare clone and whose skali-work only notes what it
# was asked, and on which branch

ERRORS=0

check_criterion() {
    local name="$1"
    local check="$2"

    if eval "$check"; then
        echo "PASS: $name"
    else
        echo "FAIL: $name"
        ERRORS=$((ERRORS + 1))
    fi
}

repo="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
unset GIT_CONFIG_COUNT

export WORK_LOG="$tmp/work.log"

# the pretend origin is a bare clone of a seed repo
git init -q -b main "$tmp/seed"
mkdir -p "$tmp/seed/scripts" "$tmp/seed/.claude-plugin" "$tmp/seed/bin"
cat > "$tmp/seed/bin/skali-work" <<'WORK'
#!/bin/sh
printf '%s: %s\n' "$(git branch --show-current)" "$*" >> "$WORK_LOG"
WORK
cp "$repo/justfile" "$tmp/seed/"
cp "$repo"/scripts/release*.sh "$tmp/seed/scripts/"
printf '#!/bin/sh\n' > "$tmp/seed/scripts/lint.sh"
cp "$tmp/seed/scripts/lint.sh" "$tmp/seed/scripts/test.sh"
chmod +x "$tmp"/seed/scripts/*.sh "$tmp/seed/bin/skali-work"
echo '{ "name": "demo", "version": "0.1.3" }' > "$tmp/seed/.claude-plugin/plugin.json"
git -C "$tmp/seed" add -A
git -C "$tmp/seed" commit -qm "start"
git clone -q --bare "$tmp/seed" "$tmp/origin.git"
# and it refuses a push to main, so that no script under test can make one
printf '#!/bin/sh\n! grep -q " refs/heads/main$"\n' > "$tmp/origin.git/hooks/pre-receive"
chmod +x "$tmp/origin.git/hooks/pre-receive"
git clone -q "$tmp/origin.git" "$tmp/work"
cd "$tmp/work" || exit 1

origin() {
    git -C "$tmp/origin.git" "$@"
}

version_on() {
    origin show "$1:.claude-plugin/plugin.json" | jq -r .version
}

# step 1: the version pull request
main_before="$(origin rev-parse main)"
echo minor | just release > "$tmp/out" 2>&1
status=$?

check_criterion "just release ends well" "[ $status -eq 0 ] || { cat '$tmp/out'; false; }"
check_criterion "it puts the new version on a branch of its own" \
    "[ \"\$(version_on chore/release-v0.2.0)\" = 0.2.0 ]"
check_criterion "it opens a pull request for that branch against main" \
    "grep -q '^chore/release-v0.2.0: pr create --title chore(release): bump version to v0.2.0 ' '$WORK_LOG'"
check_criterion "main in the origin is unchanged" \
    "[ \"\$(origin rev-parse main)\" = $main_before ]"
check_criterion "it sets no tag" "[ -z \"\$(origin tag)\" ]"
check_criterion "it leaves the checkout as it was" \
    "[ -z \"\$(git status --porcelain)\" ] && [ \"\$(git rev-parse HEAD)\" = $main_before ] && [ \"\$(git branch --format='%(refname:short)')\" = main ]"

# step 2: the tag on the merged commit
tag_commit() {
    origin rev-parse -q --verify "refs/tags/$1^{commit}"
}

refused() {
    ! just release-tag "$1" > "$tmp/out" 2>&1 && grep -q "$2" "$tmp/out" || { cat "$tmp/out"; false; }
}

check_criterion "a version that is not merged is refused" \
    "refused 0.2.0 'origin/main has version 0.1.3, not 0.2.0' && [ -z \"\$(origin tag)\" ]"

# the squash merge, and another one after it, made inside the origin
merge() {
    local commit
    commit="$(origin commit-tree "$1" -p main -m "$2")"
    origin update-ref refs/heads/main "$commit"
}
merge 'chore/release-v0.2.0^{tree}' "chore(release): bump version to v0.2.0 (#1)"
released="$(origin rev-parse main)"
merge 'main^{tree}' "a later change (#2)"

check_criterion "another version than the merged one is refused" \
    "refused 0.3.0 'origin/main has version 0.2.0, not 0.3.0' && [ -z \"\$(origin tag)\" ]"

# the checkout still has the old version
just release-tag 0.2.0 > "$tmp/out" 2>&1
status=$?
check_criterion "just release-tag ends well" "[ $status -eq 0 ] || { cat '$tmp/out'; false; }"
check_criterion "it tags the commit that brought the version to main" \
    "[ \"\$(tag_commit v0.2.0)\" = $released ]"
check_criterion "a tag that exists is refused" "refused 0.2.0 'the tag v0.2.0 exists'"

git tag -d v0.2.0 > /dev/null 2>&1
check_criterion "a tag that exists only in the origin is refused" \
    "refused 0.2.0 'the tag v0.2.0 exists' && [ \"\$(tag_commit v0.2.0)\" = $released ]"

# with the work on Gitea, the tag goes to GitHub, on the commit that is there
git clone -q --bare "$tmp/seed" "$tmp/github.git"
github() {
    git -C "$tmp/github.git" "$@"
}
git config --file "$tmp/gitconfig" "url.$tmp/github.git.insteadOf" git@github.com:club/plugin.git
export GIT_CONFIG_GLOBAL="$tmp/gitconfig"
git tag -d v0.2.0 > /dev/null 2>&1
echo '{"service": "gitea", "releases": "https://github.com/club/plugin"}' > .skali.json
check_criterion "a version that is not on GitHub yet is refused" \
    "refused 0.2.0 'main on GitHub has version 0.1.3, not 0.2.0' && [ -z \"\$(github tag)\" ]"
github fetch -q "$tmp/origin.git" main
synced="$(github commit-tree 'FETCH_HEAD^{tree}' -p main -m "feat: sync main")"
github update-ref refs/heads/main "$synced"
just release-tag 0.2.0 > "$tmp/out" 2>&1
check_criterion "it tags the commit on GitHub, which is another one there" \
    "[ \"\$(github rev-parse -q --verify 'refs/tags/v0.2.0^{commit}')\" = $synced ] || { cat '$tmp/out'; false; }"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All release tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
