#!/usr/bin/env bash
# Fetches actionable findings that live in a review BODY, not in an inline thread, for the
# PR on the current branch.
#
# Some review comments never become threads. CodeRabbit puts a finding in its review body
# when it cannot anchor it to a diff line — sections like "Outside the diff", "Additional
# findings", "Architecture review", or a plain list under "Actionable comments". A human
# reviewer may also write the request into the review summary instead of on a line.
# get-unresolved-threads.sh never sees any of these.
#
# Selection rules:
#   - CodeRabbit reviews: only those whose body carries a body-only finding, marked by
#     `<!-- cr-comment:v1:… -->` or `<!-- actionable-architecture-row:start -->`.
#     Bodies that only link to inline threads (`<!-- actionable-inline:… -->`) or only
#     report pre-merge checks are skipped: the threads script already covers those.
#   - Human reviews (author is a User, not you) with a non-empty body.
#   - Other bots are skipped.
#   - Reviews YOU reacted 🚀 (ROCKET) to are skipped: that reaction is the "handled" marker
#     set by mark-review-handled.sh. Remove the 🚀 to bring a review back.
#
# Why 🚀 and not 👍: CodeRabbit reads 👍/👎 as feedback on how useful a finding was. A
# handled-marker must not tell it "good finding" when the finding was declined.
#
# Pass --include-mine to get every matching review regardless of the 🚀 marker.
#
# Badge <picture> blocks are collapsed to their alt text ("[Critical]") to keep the body
# readable; everything else in the body is passed through as is.
set -euo pipefail

INCLUDE_MINE="${1:-}"

OWNER=$(gh repo view --json owner -q .owner.login)
REPO=$(gh repo view --json name -q .name)
PR=$(gh pr view --json number -q .number)

# last: 100 keeps the newest reviews on long-lived PRs. 100 x 20 reactions stays far below
# GitHub's 500,000-node query budget.
QUERY='query($owner: String!, $repo: String!, $pr: Int!) {
  viewer { login }
  repository(owner: $owner, name: $repo) {
    pullRequest(number: $pr) {
      reviews(last: 100) {
        nodes {
          id
          url
          state
          submittedAt
          author { __typename login }
          body
          reactions(first: 20, content: ROCKET) {
            nodes { user { login } }
          }
        }
      }
    }
  }
}'

if [ "$INCLUDE_MINE" = "--include-mine" ]; then
  SELECT='select(true)'
else
  SELECT='select(.handledByViewer | not)'
fi

JQ=".data.viewer.login as \$me
    | [ .data.repository.pullRequest.reviews.nodes[]
        | (.author.login // \"\") as \$login
        | (\$login | ascii_downcase | test(\"^coderabbitai(\\\\[bot\\\\])?\$\")) as \$cr
        | select(\$login != \$me)
        | select(
            if \$cr then (.body | test(\"<!-- cr-comment:v1:|<!-- actionable-architecture-row:start\"))
            else (.author.__typename == \"User\" and (.body | test(\"\\\\S\")))
            end)
        | {
            id, url, state, submittedAt,
            author: \$login,
            isCodeRabbit: \$cr,
            handledByViewer: ([.reactions.nodes[].user.login] | index(\$me) != null),
            body: (.body | gsub(\"<picture>.*?alt=\\\"(?<a>[^\\\"]*)\\\".*?</picture>\"; \"[\\(.a)]\"))
          }
        | $SELECT ]"

gh api graphql -f query="$QUERY" -f owner="$OWNER" -f repo="$REPO" -F pr="$PR" --jq "$JQ"
