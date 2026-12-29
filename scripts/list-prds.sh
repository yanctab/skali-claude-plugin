#!/usr/bin/env bash
# Lists the open PRDs in every repo of the GitHub organisation (or user)
# that owns the current repo, as one markdown table: how many slices each
# has, and how many of them are closed, to test, being worked on and left.
# The slices themselves are not listed.
#
# A PRD is an issue whose title starts with "PRD:". A slice is an issue
# whose "## Parent" section starts with the PRD's number.
set -euo pipefail

search_limit=1000 # the most results GitHub search returns

# search <query>: the matching issues as one JSON array
search() {
    # shellcheck disable=SC2016 # the $ are GraphQL variables
    gh api graphql --paginate --slurp -f q="$1" -f query='
        query($q: String!, $endCursor: String) {
          search(type: ISSUE, query: $q, first: 100, after: $endCursor) {
            issueCount
            pageInfo { hasNextPage endCursor }
            nodes {
              ... on Issue {
                number title url updatedAt body
                repository { nameWithOwner }
                closedByPullRequestsReferences(first: 5, includeClosedPrs: false) {
                  nodes { state }
                }
              }
            }
          }
        }' | jq --argjson limit "$search_limit" '
            if .[0].data.search.issueCount > $limit
            then error("more than \($limit) issues match; GitHub search cannot return them all")
            else [.[].data.search.nodes[]] end'
}

owner="$(gh repo view --json owner --jq .owner.login)"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# Every open issue: the PRDs and their open slices.
search "user:$owner is:issue is:open" > "$tmp/open.json"

# Closed slices are only needed for the counts, in repos with an open PRD.
repos="$(jq -r '[.[] | select(.title | startswith("PRD:")) | "repo:" + .repository.nameWithOwner]
    | unique | join(" ")' "$tmp/open.json")"
if [[ -z "$repos" ]]; then
    echo "No open PRDs in $owner."
    exit 0
fi
search "$repos is:issue is:closed Parent in:body" > "$tmp/closed.json"

jq -nr --arg owner "$owner" --slurpfile open "$tmp/open.json" --slurpfile closed "$tmp/closed.json" '
    def key: "\(.repository.nameWithOwner)#\(.number)";
    def link: "[\(.repository.nameWithOwner | split("/")[1])#\(.number)](\(.url))";
    def cell: gsub("\\|"; "\\|");
    # the text of one "## " section, trimmed
    def section($name):
        ("\n" + (.body // "") | gsub("\r"; "") | split("\n## "))
        | map(select(startswith($name + "\n")) | .[($name | length):] | gsub("^\\s+|\\s+$"; ""))
        | .[0] // "";
    def parent:
        .repository.nameWithOwner as $repo
        | section("Parent") | capture("^#(?<n>[0-9]+)") | "\($repo)#\(.n)";
    def with_parent: map(. + {parent: ([parent] | .[0])});

    ($open[0] | with_parent) as $open
    | ($closed[0] | with_parent) as $closed

    | [$open[] | select(.title | startswith("PRD:"))]
    | sort_by(.updatedAt) | reverse
    | map(key as $k | . + {
        open: [$open[] | select(.parent == $k)],
        done: ([$closed[] | select(.parent == $k)] | length)
      })
    | "| PRD | Title | Stories | Closed | To test | Being worked on | Left |", "|---|---|---|---|---|---|---|",
      # the merge closes a slice on GitHub, so none of them waits to be tested
      (.[]
       | (.open | length) as $open_slices
       | ([.open[] | select(any(.closedByPullRequestsReferences.nodes[]; .state == "OPEN"))] | length) as $working
       | "| \(link) | \(.title | ltrimstr("PRD:") | ltrimstr(" ") | cell) | \($open_slices + .done) | \(.done) | 0 | \($working) | \($open_slices - $working) |")
'
