#!/bin/bash

# Test: scripts/setup.sh refuses a git that is older than the conflict probe
# needs. git and the other tools are stand-ins, so nothing is installed.

ROOT="$(pwd)"
ERRORS=0
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

check_criterion() {
    if eval "$2"; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        ERRORS=$((ERRORS + 1))
    fi
}

mkdir -p "$WORK/bin"
for tool in jq gh just claude sudo curl; do
    printf '#!/bin/bash\n' > "$WORK/bin/$tool"
done
printf '#!/bin/bash\necho "git version $GIT_IS"\n' > "$WORK/bin/git"
chmod +x "$WORK/bin/"*

setup() { # <version of git>
    env GIT_IS="$1" HOME="$WORK/home" XDG_CONFIG_HOME="$WORK/home/.config" PATH="$WORK/bin:$PATH" \
        "$ROOT/scripts/setup.sh" > "$WORK/out" 2>&1
}
too_old() { # <version>
    ! setup "$1" && grep -q "git $1 is too old: 2.38 or later" "$WORK/out"
}

check_criterion "git older than 2.38 is refused, with what is needed" 'too_old 2.37.4 && too_old 2.4.0 && too_old 1.9.1'
check_criterion "2.38 and later pass" 'setup 2.38.0 && setup 2.53.0 && setup 3.0'

echo ""
if [ $ERRORS -eq 0 ]; then
    echo "All git version tests passed."
else
    echo "$ERRORS test(s) failed."
    exit 1
fi
