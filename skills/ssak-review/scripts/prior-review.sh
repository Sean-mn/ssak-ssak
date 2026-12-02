#!/usr/bin/env bash
# Print what I already posted on PR <n>, so a second review does not post the same finding twice. Read only.
# Usage: prior-review.sh <pr#>
# Output: "none", or "reviewed <commit sha> <review url>" for my last review, then one line per review thread I started:
#   "comment <open|resolved> <current|outdated> <path>:<line> <comment url> | <start of the comment>"
#   outdated = the commented lines changed since the comment. <line> is the line at the head, or where it was.
# Requires: bash, gh signed in (gh auth login), run inside a clone of the PR's repo. No jq: JSON goes through gh --jq.
set -euo pipefail
. "$(dirname "$0")/common.sh"

n=${1:-}
[[ "$n" =~ ^[1-9][0-9]*$ ]] || { echo "usage: $0 <pr#>" >&2; exit 2; }

pages() {
  gh api graphql --paginate -F owner='{owner}' -F name='{repo}' -F n="$n" -f query="
    query(\$owner: String!, \$name: String!, \$n: Int!, \$endCursor: String) {
      viewer { login } repository(owner: \$owner, name: \$name) { pullRequest(number: \$n) {
        $1(first: 100, after: \$endCursor) { pageInfo { hasNextPage endCursor } nodes { $2 } }
      } } }" --jq "$3"
}
last=$(pages reviews 'state url author { login } commit { oid }' "$REVIEWS_JQ" | tail -n 1)
threads=$(pages reviewThreads 'isResolved isOutdated path line originalLine comments(first: 1) { nodes { url body author { login } } }' "$REVIEW_THREADS_JQ")
if [ -z "$last$threads" ]; then echo none; exit 0; fi
if [ -n "$last" ]; then printf '%s\n' "$last"; fi
if [ -n "$threads" ]; then printf '%s\n' "$threads"; fi
