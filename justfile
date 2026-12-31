# skali-claude-plugin: every task goes through a recipe here.
# Recipes are thin; the logic is in scripts/.

set shell := ["bash", "-euo", "pipefail", "-c"]

# list the recipes
default:
    @{{ just_executable() }} --justfile {{ justfile() }} --list

# validate the plugin: lint, then test (a plugin has no compile step)
build: lint test

# validate the JSON manifests and the shell scripts
lint:
    @scripts/lint.sh

# check the plugin structure and run every tests/test-*.sh
test:
    @scripts/test.sh

# try features, stories and pull requests on a Gitea of its own (needs skali-factory)
test-gitea:
    @tests/gitea-round.sh

# run the live agent evals with the claude CLI (slow, costs tokens)
evals:
    @SKALI_RUN_EVALS=1 bash tests/test-evals.sh

# nothing to clean for a plugin
clean:
    @echo "Nothing to clean for a Claude plugin."

# show how to load this working copy into Claude Code
install:
    @scripts/install.sh

# install the tools needed to work on this plugin (git, jq, just, gh, claude)
setup:
    @scripts/setup.sh

# open a pull request with the new version (interactive)
release:
    @scripts/release.sh

# after it is on main on GitHub: tag that commit there, which starts the release
release-tag version:
    @scripts/release-tag.sh "{{ version }}"

# no packaging step: the plugin is distributed from git
package:
    @echo "Claude plugins are distributed from git; no packaging step."

# no generated docs: see README.md and the skill and agent files
docs:
    @echo "Documentation is README.md and the individual command, skill and agent files."
