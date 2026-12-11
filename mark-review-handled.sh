#!/usr/bin/env bash
# Marks a review's body findings as handled by reacting 🚀 (ROCKET) to the review, so the
# next run of get-review-findings.sh skips it.
#
# Usage: mark-review-handled.sh <review_id>
#
# A review body has no thread to reply in and nothing to resolve: this reaction is the only
# "done" state it can carry. Remove the 🚀 on GitHub to bring the review back.
#
# 🚀 rather than 👍, because CodeRabbit reads 👍/👎 as feedback on the finding itself.
set -euo pipefail

if [ $# -ne 1 ]; then
  echo "usage: mark-review-handled.sh <review_id>" >&2
  exit 64
fi

QUERY='mutation($subjectId: ID!) {
  addReaction(input: { subjectId: $subjectId, content: ROCKET }) {
    subject { id }
  }
}'

gh api graphql -f query="$QUERY" -f subjectId="$1" \
  --jq '"marked handled 🚀: " + .data.addReaction.subject.id'
