#!/usr/bin/env bash
# Lists the open PRDs in every repo of the GitHub organisation (or user)
# that owns the current repo, and the status of their open slices, as two
# markdown tables.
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
                  nodes { number state isDraft }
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

# Every open issue, not only the slices: a blocker can be any issue.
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
    | (reduce $open[] as $i ({}; .[$i | key] = true)) as $is_open

    # Sets .state (ready, waiting or PR open) and .status, its description.
    | def with_status:
        .repository.nameWithOwner as $repo
        | [.closedByPullRequestsReferences.nodes[] | select(.state == "OPEN")] as $prs
        | section("Blocked by") as $blocked
        # A blocker can be followed by its title in parentheses, which can
        # itself mention other issues.
        | [$blocked | split("\n")[] | gsub("\\(.*\\)"; "") | scan("#([0-9]+)")[0]
           | select($is_open["\($repo)#\(.)"])] as $waiting
        | (if (.body // "") | test("Type:\\**\\s*HITL|\\*\\*HITL|This is HITL") then " (by hand)" else "" end) as $hand
        | if ($prs | length) > 0 then
            .state = "PR open"
            | .status = ($prs | map((if .isDraft then "draft PR" else "PR" end) + " #\(.number)") | join(", ")) + " open"
          elif ($waiting | length) > 0 then
            .state = "waiting" | .status = "waiting on " + ($waiting | map("#" + .) | join(", "))
          elif $blocked != "" and ($blocked | test("^\\W*none"; "i") | not) and ($blocked | test("#[0-9]") | not) then
            .state = "waiting" | .status = "waiting, see the issue"
          else .state = "ready" | .status = "ready" end
        | .status += $hand;

    [$open[] | select(.title | startswith("PRD:"))]
    | sort_by(.updatedAt) | reverse
    | map(key as $k | . + {
        open: ([$open[] | select(.parent == $k) | with_status] | sort_by(.number)),
        done: ([$closed[] | select(.parent == $k)] | length)
      })
    | "\(length) open PRD(s) in \($owner)", "",
      "| PRD | Title | Slices done | Open slices | Updated |", "|---|---|---|---|---|",
      (.[]
       | ((.open | length) + .done) as $total
       | "| \(link) | \(.title | ltrimstr("PRD:") | ltrimstr(" ") | cell) | "
         + (if $total == 0 then "no slices" else "\(.done) of \($total)" end) + " | "
         + (.open as $slices
            | if ($slices | length) == 0 then "none" else
                [("PR open", "ready", "waiting") as $s
                 | ([$slices[] | select(.state == $s)] | length)
                 | select(. > 0) | "\(.) \($s)"] | join(", ")
              end)
         + " | \(.updatedAt[:10]) |"),
      (if any(.[]; (.open | length) > 0) then
        "", "Open slices", "",
        "| PRD | Slice | Title | Status |", "|---|---|---|---|",
        (.[] | .number as $prd | .open[]
         | "| #\($prd) | \(link) | \(.title | cell) | \(.status) |")
       else empty end)
'
