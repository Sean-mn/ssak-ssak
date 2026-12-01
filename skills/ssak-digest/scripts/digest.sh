#!/usr/bin/env bash
# Summarize authored commits, GitHub PRs, worktrees, and ssak branches without writes.
# Usage: digest.sh [since] (default: 7 days ago)
# Output: author, since, commit <sha> <date> <ref> <subject>, unpushed <sha>,
#   gh <ok|skipped>, pr <state> <number> <url> <head> <title>,
#   worktree <ref> <active|prunable> <path>, ssak-branch <ref>.
# Exit 2: invalid arguments.
# Requires: bash, git; gh optional.
set -euo pipefail

since=${1-7 days ago}
if [ "$#" -gt 1 ] || [[ "$since" =~ ^[[:space:]]*$ || "$since" = *[[:cntrl:]]* ]]; then
  echo 'Usage: digest.sh [since]' >&2
  exit 2
fi
if [ "$(git rev-parse --is-inside-work-tree)" != true ]; then
  echo 'Run digest.sh inside a Git worktree.' >&2
  exit 1
fi

age=$(git rev-parse --since="$since")
if ! [[ "$age" =~ ^--max-age=[0-9]+$ ]]; then
  echo 'Invalid Git date.' >&2
  exit 2
fi
identity=$(git var GIT_AUTHOR_IDENT)
author=${identity% * *}
email=${author##*<}
printf 'author %s\nsince %s\n' "$author" "$since"

# Include detached HEAD when present. Unborn branches still allow a worktree inventory.
revisions=(--branches)
if git rev-parse --verify -q HEAD >/dev/null; then
  revisions+=(HEAD)
fi
git log "${revisions[@]}" --since-as-filter="$since" --fixed-strings --author="<$email" \
  --source --format='commit %H %aI %S %s' --
git log "${revisions[@]}" --not --remotes --since-as-filter="$since" \
  --fixed-strings --author="<$email" --format='unpushed %H' --

cutoff=${age#--max-age=}
pr_query='.[] | select(.state == "OPEN" or (.state == "MERGED" and (.mergedAt | fromdateiso8601) >= '"$cutoff"')) |
  "pr \(.state) \(.number) \(.url) \(.headRefName) \(.title | gsub("[[:cntrl:]]"; " "))"'
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1 &&
  prs=$(gh pr list --author @me --state all --limit 30 \
    --json state,number,url,headRefName,title,mergedAt --jq "$pr_query" 2>/dev/null); then
  printf 'gh ok\n'
  if [ -n "$prs" ]; then printf '%s\n' "$prs"; fi
else
  printf 'gh skipped\n'
fi

git worktree list --porcelain | awk '
  /^worktree / { path = substr($0, 10); ref = "HEAD"; status = "active" }
  /^branch /   { ref = substr($0, 8) }
  /^prunable( |$)/ { status = "prunable" }
  /^$/ && path != "" { print "worktree", ref, status, path; path = "" }
'
git for-each-ref --format='ssak-branch %(refname)' refs/heads/ssak/
