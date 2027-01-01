#!/bin/bash

# Tests for "skali-work plugin probe", which says whether the installed plugin
# is the one the marketplace pins. The marketplace, its folder, its plugin and
# Claude Code's record of marketplaces are all stand-ins in a temporary folder.

ROOT="$(pwd)"
SKALI_WORK="$ROOT/bin/skali-work"
ERRORS=0
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

export HOME="$WORK/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
unset CLAUDE_CONFIG_DIR
mkdir -p "$HOME/.claude/plugins" "$WORK/elsewhere"

check_criterion() {
    if eval "$2"; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        echo "  output: $output (exit $code)"
        ERRORS=$((ERRORS + 1))
    fi
}

market="$WORK/marketplace.git"
seed="$WORK/seed"
folder="$WORK/folder"
plugin="$folder/plugins/skali-dev"

# the installed plugin: a repo of its own with three commits in a row, and one
# that branches off the first
git init -q -b main "$WORK/plugin"
for n in 1 2 3; do
    git -C "$WORK/plugin" commit -q --allow-empty -m "$n"
done
first="$(git -C "$WORK/plugin" rev-parse HEAD~2)"
second="$(git -C "$WORK/plugin" rev-parse HEAD~1)"
third="$(git -C "$WORK/plugin" rev-parse HEAD)"

git init -q --bare -b main "$market"
git init -q -b main "$seed"
git -C "$seed" remote add origin "$market"

pin() { # <commit>: the marketplace's main now pins it
    git -C "$seed" update-index --add --cacheinfo "160000,$1,plugins/skali-dev"
    git -C "$seed" commit -q --allow-empty -m pin
    git -C "$seed" push -q origin main
}

# the marketplace folder as it was before anything was bumped
pin "$second"
git clone -q "$market" "$folder"
rmdir "$plugin" 2> /dev/null
git clone -q "$WORK/plugin" "$plugin"

record() { # <the marketplaces as JSON>
    printf '%s\n' "$1" > "$HOME/.claude/plugins/known_marketplaces.json"
}
known="{\"yanctab-marketplace\": {\"source\": {\"source\": \"directory\", \"path\": \"$folder\"}}}"
record "$known"

installed() { git -C "$plugin" checkout -q --detach "$1"; } # <commit>

probe() { # from a folder that is in no repo; the answer is what is on stdout
    output="$(cd "$WORK/elsewhere" && "$SKALI_WORK" plugin probe 2> "$WORK/stderr")"
    code=$?
}

installed "$second"
probe
check_criterion "the pinned commit is installed: matches" '[[ "$output" == matches ]]'
check_criterion "matches exits 0" '[[ $code -eq 0 ]]'

# the marketplace is bumped, and the folder has not moved: it does not even
# have the newly pinned commit
pin "$third"
git -C "$plugin" update-ref refs/heads/main "$second"
git -C "$plugin" remote remove origin
git -C "$plugin" for-each-ref --format='delete %(refname)' refs/remotes refs/tags |
    git -C "$plugin" update-ref --stdin
installed "$second"
before="$(git -C "$folder" for-each-ref; git -C "$folder" rev-parse HEAD)"
probe
check_criterion "an older commit is installed: behind, with the command" \
    '[[ "$output" == "behind: run just --justfile $folder/justfile update" ]]'
check_criterion "behind exits 0" '[[ $code -eq 0 ]]'
check_criterion "the probe moves nothing in the marketplace folder" \
    '[[ "$(git -C "$folder" for-each-ref; git -C "$folder" rev-parse HEAD)" == "$before" ]]'

# the checkout was moved on by hand, past the pin
git -C "$plugin" fetch -q "$WORK/plugin" main
pin "$second"
installed "$third"
probe
check_criterion "a newer commit than the pin is installed: ahead, without a command" \
    '[[ "$output" == "ahead: the marketplace needs a bump" && $code -eq 0 ]]'

# a commit that the pin does not have, without one that the pin has
git -C "$plugin" checkout -q --detach "$first"
git -C "$plugin" commit -q --allow-empty -m elsewhere
probe
check_criterion "both ahead of the pin and behind it: behind" \
    '[[ "$output" == "behind: run "* && $code -eq 0 ]]'

cannot_tell() { # <when>
    probe
    check_criterion "$1: cannot tell, exit 0" '[[ "$output" == "cannot tell" && $code -eq 0 ]]'
}

mv "$market" "$market.away"
cannot_tell "the marketplace's main cannot be reached"
mv "$market.away" "$market"

# a plugin folder that nothing was checked out in, as before "just setup"
mv "$plugin" "$WORK/plugin.away"
mkdir "$plugin"
cannot_tell "the plugin is not checked out"
rmdir "$plugin"
cannot_tell "there is no plugin folder"
mv "$WORK/plugin.away" "$plugin"

git -C "$seed" update-index --force-remove plugins/skali-dev
git -C "$seed" commit -q -m unpin
git -C "$seed" push -q origin main
cannot_tell "the marketplace's main pins no plugin"
pin "$second"

record '{}'
cannot_tell "the marketplace is not added"
record '{"yanctab-marketplace": {"source": {"source": "github", "repo": "a/b"}}}'
cannot_tell "the marketplace is not a folder"
record 'not JSON'
cannot_tell "Claude Code's record cannot be read"
rm "$HOME/.claude/plugins/known_marketplaces.json"
cannot_tell "Claude Code has no record of marketplaces"
record "$known"

readme() { tr -s '\n ' ' ' < "$ROOT/README.md" | grep -qF -- "$1"; }
check_criterion "the README describes the probe and its answers" \
    "readme 'skali-work plugin probe' && readme '| \`matches\` |' &&
     readme '| \`behind: run <command>\` |' && readme '| \`ahead: the marketplace needs a bump\` |' &&
     readme '| \`cannot tell\` |' && readme 'always exits 0'"

if [[ $ERRORS -ne 0 ]]; then
    echo "$ERRORS check(s) failed."
    exit 1
fi
