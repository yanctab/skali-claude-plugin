#!/bin/bash

# The workflows and the owners list, under the rules of the repo's settings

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

check_criterion "every action is pinned to a full commit, with its version in a comment" \
    "! grep -hE '^[[:space:]]*(- )?uses:' .github/workflows/*.yml | grep -vqE '@[0-9a-f]{40} # v[0-9]+\.[0-9]+\.[0-9]+\$'"

# the lines of the top-level permissions block
top_permissions() {
    awk '/^permissions:/ {on=1; next} /^[^ #]/ {on=0} on && NF' "$1" | xargs
}

check_criterion "every workflow has read access only by default" \
    "( for f in .github/workflows/*.yml; do [ \"\$(top_permissions \$f)\" = 'contents: read' ] || exit 1; done )"

check_criterion "only the release job may write, and says so itself" \
    "[ \"\$(grep -h ': write' .github/workflows/*.yml | xargs)\" = 'contents: write' ] && awk '/^  release:/ {job=1} job && /^      contents: write/ {found=1} END {exit !found}' .github/workflows/release.yml"

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All workflow tests passed."
    exit 0
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
