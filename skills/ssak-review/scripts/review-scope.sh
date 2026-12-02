#!/usr/bin/env bash
# Compare a completed review's base with the current PR, or save its scope after posting.
# Usage: review-scope.sh <select|record> <pr#> <head-oid> <base-name> <base-oid> <reviewed-oid> <review-url>
# Prints "full <reason>", "incremental <reviewed-oid>", or "recorded". Exit 2: invalid arguments.
# Requires: bash, git. Run in the PR's repository with the captured commits available.
set -euo pipefail
usage() { echo "usage: $0 <select|record> <pr#> <head-oid> <base-name> <base-oid> <reviewed-oid> <review-url>" >&2; exit 2; }
[ "$#" = 7 ] || usage
mode=$1; n=$2; head=$3; base=$4; base_oid=$5; previous=$6; url=$7
case "$mode" in select|record) ;; *) usage ;; esac
oid='^([0-9a-f]{40}|[0-9a-f]{64})$'
[[ "$n" =~ ^[1-9][0-9]*$ && "$head" =~ $oid && "$base_oid" =~ $oid ]] || usage
git check-ref-format "refs/heads/$base" || usage
key="ssak.review-$n.scope"
merge_base=$(git merge-base --all "$base_oid" "$head" 2>/dev/null) || merge_base=
if ! [[ "$merge_base" =~ $oid ]]; then
  echo "full missing or ambiguous merge base"; exit 0
fi
if [ "$mode" = record ]; then
  [[ "$previous" = "$head" && -n "$url" && "$url" != *[[:space:]]* ]] || usage
  git config --local "$key" "$url $head $base $merge_base"
  echo recorded
elif ! [[ "$previous" =~ $oid ]] || ! git merge-base --is-ancestor "$previous" "$head" 2>/dev/null; then
  echo "full previous head unavailable or history rewritten"
elif [ "$(git config --local --get "$key" || true)" != "$url $previous $base $merge_base" ]; then
  echo "full missing review record or changed base"
else
  echo "incremental $previous"
fi
