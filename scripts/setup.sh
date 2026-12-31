#!/usr/bin/env bash
# Installs the tools needed to work on this plugin. Safe to run again.
set -euo pipefail

apt_install() {
    sudo apt-get install -y "$@"
}

command -v git > /dev/null 2>&1 || apt_install git
# skali-work finds conflicts with "git merge-tree --write-tree"
git_version="$(git --version | awk '{print $3}')"
if [[ "$(printf '2.38\n%s\n' "$git_version" | sort -V | head -n 1)" != 2.38 ]]; then
    echo "setup: git $git_version is too old: 2.38 or later is needed. Upgrade git and run just setup again." >&2
    exit 1
fi
command -v jq > /dev/null 2>&1 || apt_install jq
command -v gh > /dev/null 2>&1 || apt_install gh

if ! command -v just > /dev/null 2>&1; then
    # packaged on recent Debian/Ubuntu; otherwise the official installer
    apt_install just || {
        mkdir -p "$HOME/.local/bin"
        curl --proto '=https' --tlsv1.2 -sSf https://just.systems/install.sh |
            bash -s -- --to "$HOME/.local/bin"
    }
fi

command -v claude > /dev/null 2>&1 || curl -fsSL https://code.claude.com/install.sh | sh

echo ""
echo "Install the skill-creator plugin in Claude Code (used to work on skills):"
echo "  /plugin marketplace add claude-plugins-official/skill-creator"
echo "  /plugin install skill-creator@skill-creator"

echo ""
echo "GitHub account that agent sessions use:"
# a warning, not a failed setup: creating the account is a step for a person
"$(dirname "$0")/../bin/skali-agents-account" || true
