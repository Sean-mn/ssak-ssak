#!/usr/bin/env bash
# Summarize a committed branch for the verifier without changing its checkout.
# Usage: verify-preflight.sh <worktree> <base> [expected-head]
# Output: head <sha>; merge-conflict <none|conflict:<tab-separated paths>|skipped:<reason>>;
# diff-stat files=<n> insertions=<n> deletions=<n>; debug-leftovers <path>:<line> <text> (or none);
# support-floor-files <space-separated root paths|none>.
# Exit 2: invalid input, tracked worktree changes or unexpected HEAD.
# Requires: bash, git, awk, paste. Git 2.38+ for the merge check.
set -euo pipefail
export LC_ALL=C

refuse() { printf '%s\n' "$*" >&2; exit 2; }
[ "$#" -eq 2 ] || [ "$#" -eq 3 ] || refuse "usage: $0 <worktree> <base> [expected-head]"
worktree=$1
base=$2
[ -n "$worktree" ] && [ -n "$base" ] || refuse "worktree and base must be non-empty"
in_tree() { git -C "$worktree" "$@"; }

[ "$(in_tree rev-parse --is-inside-work-tree 2>/dev/null)" = true ] || refuse "not a git worktree: $worktree"
head=$(in_tree rev-parse --verify HEAD 2>/dev/null) || refuse "no HEAD commit in $worktree"
printf 'head %s\n' "$head"
if [ "$#" -eq 3 ] && [ "$3" != "$head" ]; then
  refuse "HEAD mismatch: expected $3, found $head"
fi

dirty=$(in_tree status --porcelain=v1 --untracked-files=no --ignore-submodules=none) || refuse "cannot inspect worktree"
[ -z "$dirty" ] || refuse "tracked changes in verification worktree:
$dirty"

# Resolve local branches (including stacked branches with a slash) before looking for a remote.
canonical=$(in_tree rev-parse --symbolic-full-name --verify --end-of-options "$base" 2>/dev/null || true)
merge_result=
case ${canonical:-$base} in
  refs/remotes/*) remote_ref=${canonical:-$base}; remote_ref=${remote_ref#refs/remotes/} ;;
  refs/*) remote_ref= ;;
  */*) remote_ref=$base ;;
  *) remote_ref= ;;
esac
if [[ "$remote_ref" == */* ]]; then
  remote=${remote_ref%%/*}
  branch=${remote_ref#*/}
  if in_tree remote get-url -- "$remote" >/dev/null 2>&1 &&
     in_tree check-ref-format "refs/heads/$branch"; then
    tracking="refs/remotes/$remote/$branch"
    if ! GIT_TERMINAL_PROMPT=0 in_tree fetch -q --no-tags --no-recurse-submodules --no-write-fetch-head \
      --refmap= -- "$remote" "+refs/heads/$branch:$tracking" 2>/dev/null; then
      merge_result=skipped:fetch-failed
    fi
    base=$tracking
  fi
fi
base_sha=$(in_tree rev-parse --verify --end-of-options "$base^{commit}" 2>/dev/null) ||
  refuse "base does not resolve to a commit: $base"

if [ -z "$merge_result" ]; then
  if merge=$(in_tree -c core.quotePath=true merge-tree --write-tree --name-only "$base_sha" "$head" 2>/dev/null); then
    merge_result=none
  else
    case $? in
      1)
        paths=$(printf '%s\n' "$merge" | awk 'NR == 1 { next } $0 == "" { exit } { printf "%s%s", sep, $0; sep = "\t" }')
        merge_result="conflict:$paths"
        ;;
      129) merge_result=skipped:merge-tree-unsupported ;;
      *) merge_result=skipped:merge-tree-failed ;;
    esac
  fi
fi
printf 'merge-conflict %s\n' "$merge_result"

# Read numstat and the patch in one pass. Hunk headers give the line numbers in HEAD.
in_tree -c core.quotePath=true diff --numstat --patch -U0 --no-color --no-ext-diff \
  --no-textconv --no-relative --find-renames --src-prefix=a/ --dst-prefix=b/ "$base_sha...$head" -- |
  awk '
    function print_stat() {
      printf "diff-stat files=%d insertions=%d deletions=%d\n", files, insertions, deletions
      printed_stat = 1
    }
    /^diff --git / {
      if (!printed_stat) print_stat()
      in_hunk = 0
      next
    }
    !printed_stat && /^([0-9]+|-)\t([0-9]+|-)\t/ {
      split($0, stat, "\t")
      files++
      insertions += stat[1] + 0
      deletions += stat[2] + 0
      next
    }
    !in_hunk && /^\+\+\+ / {
      path = substr($0, 5)
      sub(/^b\//, "", path)
      sub(/^"b\//, "\"", path)
      sub(/\t$/, "", path)
      next
    }
    /^@@ / { line = substr($3, 2) + 0; in_hunk = 1; next }
    in_hunk && /^ / { line++; next }
    in_hunk && /^\+/ {
      text = substr($0, 2)
      sub(/\r$/, "", text)
      if (text ~ /(^|[^[:alnum:]_])(console[.]log|debugger|FIXME|pdb[.]set_trace)([^[:alnum:]_]|$)|(^|[^[:alnum:]_])println!/ ||
          (text ~ /(^|[^[:alnum:]_])TODO([^[:alnum:]_]|$)/ &&
           text !~ /#[1-9][0-9]*|\/issues\/[1-9][0-9]*|[A-Z][A-Z0-9]*-[1-9][0-9]*/)) {
        printf "debug-leftovers %s:%d %s\n", path, line, text
        found_debug = 1
      }
      line++
    }
    END {
      if (!printed_stat) print_stat()
      if (!found_debug) print "debug-leftovers none"
    }'

support=$(in_tree ls-tree --full-tree --name-only "$head" -- \
  package.json .nvmrc .node-version .browserslistrc tsconfig.json pyproject.toml setup.cfg setup.py \
  go.mod Cargo.toml Package.swift build.gradle build.gradle.kts | paste -sd ' ' -)
printf 'support-floor-files %s\n' "${support:-none}"
