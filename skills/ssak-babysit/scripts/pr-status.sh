#!/usr/bin/env bash
# Print a GitHub pull request's status. Read only.
# Usage: pr-status.sh [owner/repo] <pr#>
# Output:
#   pr <state> <draft|ready> <mine|by <author>> head <sha> base <base> mergeable <state> merge_state <state> review <decision|NONE> <url>
#   checks pass=<n> fail=<n> cancel=<n> pending=<n>
#   failing <name> | <link|->   (includes cancelled checks)
#   pending <name>
#   threads open=<n> answered=<n>   (unresolved only; answered means my comment is last)
# Exit 2: invalid arguments.
# Requires: bash, gh signed in, a clone of the PR's repo when owner/repo is omitted.
set -euo pipefail

usage() {
  echo "usage: $0 [owner/repo] <pr#>" >&2
  exit 2
}

repo_pattern='^[A-Za-z0-9][A-Za-z0-9-]*/[A-Za-z0-9_.-]+$'
case $# in
  1) n=$1 ;;
  2) repo=$1; n=$2; [[ "$repo" =~ $repo_pattern ]] || usage ;;
  *) usage ;;
esac
[[ "$n" =~ ^[1-9][0-9]*$ ]] || usage
if [ "$#" -eq 1 ]; then
  repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
fi

# Fetch only the last commenter and resolution state, on every page of threads.
query='
query($owner: String!, $name: String!, $n: Int!, $endCursor: String) {
  viewer { login }
  repository(owner: $owner, name: $name) {
    pullRequest(number: $n) {
      state isDraft mergeable mergeStateStatus reviewDecision headRefName headRefOid baseRefName url author { login }
      reviewThreads(first: 100, after: $endCursor) {
        pageInfo { hasNextPage endCursor }
        nodes { isResolved comments(last: 1) { nodes { author { login } } } }
      }
    }
  }
}'
pr_jq='
.data | .viewer.login as $me | .repository.pullRequest |
if . == null then error("pull request status is unavailable") else . end |
"pr \(.state) \(if .isDraft then "draft" else "ready" end) \(if .author.login == $me then "mine" else "by \(.author.login // "ghost")" end) head \(.headRefOid) base \(.baseRefName) mergeable \(.mergeable) merge_state \(.mergeStateStatus) review \(.reviewDecision // "NONE") \(.url)",
"head_ref \(.headRefName)",
([.reviewThreads.nodes[] | select(.isResolved == false) | .comments.nodes[0].author.login == $me] as $answered |
  "thread_page \([$answered[] | select(. == false)] | length) \([$answered[] | select(.)] | length)")'
pages=$(gh api graphql --paginate -f owner="${repo%/*}" -f name="${repo#*/}" -F n="$n" -f query="$query" --jq "$pr_jq")

pr_line=
head_ref=
open=0
answered=0
while read -r key value rest; do
  case "$key" in
    pr) pr_line=${pr_line:-"pr $value $rest"} ;;
    head_ref) head_ref=${head_ref:-"$value"} ;;
    thread_page) open=$((open + value)); answered=$((answered + rest)) ;;
  esac
done <<< "$pages"
if [ -z "$pr_line" ] || [ -z "$head_ref" ]; then
  echo "could not read pull request status" >&2
  exit 1
fi

checks_jq='
def one_line: gsub("[[:cntrl:]]"; " ");
def count($bucket): map(select(.bucket == $bucket)) | length;
"checks pass=\(count("pass")) fail=\(count("fail")) cancel=\(count("cancel")) pending=\(count("pending"))",
(.[] | select(.bucket == "fail" or .bucket == "cancel") | "failing \(.name | one_line) | \(if (.link // "") == "" then "-" else .link | one_line end)"),
(.[] | select(.bucket == "pending") | "pending \(.name | one_line)")'
# With --json, gh reports failing and pending checks as data. It errors when
# no checks exist. Only that specific error is a valid empty check list.
checks_status=0
checks=$(gh pr checks "${pr_line##* }" --json name,bucket,link --jq "$checks_jq" 2>&1) || checks_status=$?
if [ "$checks_status" -ne 0 ]; then
  if [ "$checks_status" -eq 1 ] && [ "$checks" = "no checks reported on the '$head_ref' branch" ]; then
    checks='checks pass=0 fail=0 cancel=0 pending=0'
  else
    printf '%s\n' "$checks" >&2
    exit 1
  fi
fi

printf '%s\n%s\nthreads open=%s answered=%s\n' "$pr_line" "$checks" "$open" "$answered"
