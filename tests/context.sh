#!/usr/bin/env bash
# Exercise the installed reader and its worker lifecycle in throwaway worktrees.
set -euo pipefail
plugin=$(cd "$(dirname "$0")/.." && pwd)
ctx="$plugin/context/read.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/repo with spaces 문서"
git init -q "$repo"
cd "$repo"
git -c user.email=test@example.org -c user.name=test commit -qm init --allow-empty
git worktree add -qb worker "$tmp/worktree" HEAD
cd "$tmp/worktree"
read_ctx() { bash "$ctx" "$@"; }
log=$(read_ctx new-log)
other=$(read_ctx new-log)
[ "$log" != "$other" ] && [ -f "$log" ] && [ -f "$other" ] || exit 1
[ -z "$(git status --porcelain)" ]
printf 'first\nsecond\n마지막\n' > 'live code'
[ "$(read_ctx range 'live code' 2 3)" = "$(printf '2:second\n3:마지막')" ]
echo 'current' > 'live code'
[ "$(read_ctx range 'live code' 1 1)" = '1:current' ]
if read_ctx range 'live code' 2 1; then exit 1; fi
if read_ctx range 'live code' 2 3; then exit 1; fi

printf 'small complete log\n' > "$log"
read_ctx search "$log" missing 0 | grep -q 'small complete log'
awk 'BEGIN { for (i=1;i<=5000;i++) print "ordinary output " i }' > "$log"
printf 'before failure\nFAILED test_late_case\nexpected 42, got 11\n' >> "$log"
printf '%s\n' 'literal A[B].C\D' >> "$log"
printf 'last line\n' >> "$log"
status=0
read_ctx check "$log" 23 > "$tmp/show" || status=$?
[ "$status" = 23 ]
grep -q '^exit 23$' "$tmp/show"
grep -q '^5002:FAILED test_late_case' "$tmp/show"
grep -q 'expected 42, got 11' "$tmp/show"
[ "$(wc -c < "$tmp/show")" -lt 4096 ]
read_ctx search "$log" 'late_case' 0 > "$tmp/search"
grep -q '^5002:FAILED test_late_case' "$tmp/search"
read_ctx find "$log" 'a[b].c\d' > "$tmp/find"
grep -q '^5004:literal' "$tmp/find"
read_ctx check "$log" 0 > "$tmp/show"
grep -q 'last line' "$tmp/show"
status=0
read_ctx search "$log" missing 1 > "$tmp/search" || status=$?
[ "$status" = 1 ]
grep -q 'matching lines 0' "$tmp/search"
[ "$(read_ctx range "$log" 4500 4500)" = '4500:ordinary output 4500' ]
[ "$(wc -l < "$log")" -eq 5005 ]

[ -z "$(read_ctx resume-hook)" ]
printf 'Issue 7: retain decision A; check %s next\n' "$log" | read_ctx checkpoint
grep -q 'SessionStart' <<< "$(read_ctx resume-hook)"
echo new > 'untracked work'
read_ctx resume > "$tmp/resumed"
grep -q 'retain decision A' "$tmp/resumed"
grep -q 'untracked work' "$tmp/resumed"
if read_ctx checkpoint < "$log"; then exit 1; fi
read_ctx resume > "$tmp/resumed"
grep -q 'retain decision A' "$tmp/resumed"
cd "$repo"
[ -z "$(read_ctx resume)" ]
[ -z "$(read_ctx resume-hook)" ]
cd "$tmp"
[ -z "$(read_ctx resume-hook)" ]
echo 'context reader passed'
