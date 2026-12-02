#!/usr/bin/env bash
# Check explicit project rules against a literal branch and every outgoing commit.
# Usage: check-conventions.sh <repo> <branch> <base-oid> <head-oid> [<rule> <value>]...
# Rules: --branch-ere, --subject-ere, --require-trailer, --forbid-trailer (repeatable).
# Output: checked head and commit count, or mismatches with actual values. Exit 1: mismatch; 2: invalid input.
# Requires: bash, git.
set -euo pipefail
refuse() { echo "$*" >&2; exit 2; }
[ "$#" -ge 4 ] || refuse "expected repo, branch, base OID and head OID"
repo=$1; branch=$2; base=$3; head=$4; shift 4
in_repo() { git -C "$repo" "$@"; }
for oid in "$base" "$head"; do
  [[ "$oid" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] && [ "$(in_repo cat-file -t "$oid")" = commit ] ||
    refuse "invalid commit: $oid"
done
git check-ref-format "refs/heads/$branch" && [ "$(in_repo rev-parse --verify "refs/heads/$branch")" = "$head" ] ||
  refuse "branch missing or changed: $branch"
commits=$(in_repo rev-list --reverse "$base..$head")
[ -n "$commits" ] || refuse "empty commit range"
matches() { [[ "$1" =~ $2 ]]; }
failed=0
while [ "$#" -gt 0 ]; do
  [ "$#" -ge 2 ] && [ -n "$2" ] || refuse "missing rule value"
  rule=$1; value=$2; shift 2
  case "$rule" in
    --branch-ere|--subject-ere)
      regex_status=0
      matches "" "$value" || regex_status=$?
      [ "$regex_status" != 2 ] || refuse "invalid ERE: $value" ;;
    --require-trailer|--forbid-trailer) [[ "$value" =~ ^[[:alnum:]-]+$ ]] || refuse "invalid trailer key: $value" ;;
    *) refuse "unknown rule: $rule" ;;
  esac
  if [ "$rule" = --branch-ere ]; then
    if ! matches "$branch" "$value"; then echo "branch $branch fails $rule $value"; failed=1; fi
    continue
  fi
  for sha in $commits; do
    if [ "$rule" = --subject-ere ]; then
      actual=$(in_repo show -s --format=%s "$sha")
      matches "$actual" "$value" && continue
    else
      actual=$(in_repo show -s --format="%(trailers:key=$value,only)" "$sha")
      if [ "$rule" = --require-trailer ] && [ -n "$actual" ]; then continue; fi
      if [ "$rule" = --forbid-trailer ] && [ -z "$actual" ]; then continue; fi
    fi
    printf 'commit %s fails %s %s: %s\n' "$sha" "$rule" "$value" "${actual:-missing}"
    failed=1
  done
done
[ "$failed" = 0 ] || exit 1
printf 'checked %s %s commits=%s\n' "$branch" "$head" "$(printf '%s\n' "$commits" | wc -l | tr -d ' ')"
