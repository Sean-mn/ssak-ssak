#!/usr/bin/env bash
# Preview merge conflicts, save a local backup, or check a resolution.
# Usage: conflict-prep.sh scan [base-ref] | backup | check-resolved
# Output: scan prints branch, head, base, status and conflict records.
#         backup prints "backup <ref> <sha>". check-resolved lists unmerged or marker paths.
# Exit 2: unsafe input/state, or unresolved paths. Exit 1: Git could not preview the merge.
# Requires: bash, git 2.38 or newer.
set -euo pipefail

die() { printf '%s\n' "$*" >&2; exit 2; }
usage() { die "usage: conflict-prep.sh scan [base-ref] | backup | check-resolved"; }

read_head() {
  branch=$(git symbolic-ref -q HEAD) || die "HEAD is detached"
  branch=${branch#refs/heads/}
  head=$(git rev-parse --verify HEAD) || die "HEAD has no commit"
}

print_path() {
  # Keep one output record per path, including paths with control characters.
  case "$2" in
    *[[:cntrl:]]*) printf '%s %q\n' "$1" "$2" ;;
    *) printf '%s %s\n' "$1" "$2" ;;
  esac
}

report_paths() {
  local path
  while IFS= read -r -d '' path; do
    print_path "$1" "$path"
  done
}

scan() {
  local remote remotes remote_head state dirty base base_sha objects scratch rc=0
  export GIT_NO_LAZY_FETCH=1
  read_head
  case "$branch" in
    main|master|develop) die "protected branch: $branch" ;;
  esac
  remotes=$(git remote)
  while IFS= read -r remote; do
    [ -n "$remote" ] || continue
    remote_head=$(git symbolic-ref -q "refs/remotes/$remote/HEAD") || continue
    [ "$remote_head" != "refs/remotes/$remote/$branch" ] || die "default branch: $branch"
  done <<< "$remotes"
  for state in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-merge rebase-apply sequencer; do
    [ ! -e "$(git rev-parse --git-path "$state")" ] || die "Git operation in progress: $state"
  done
  dirty=$(git -c core.fsmonitor=false --no-optional-locks status --porcelain=v1 \
    --untracked-files=all --ignore-submodules=none)
  [ -z "$dirty" ] || die "working tree or index is dirty"

  if [ "$#" = 1 ]; then
    base=$1
  else
    base=$(bash "$script_dir/../../ssak-issue/scripts/base-branch.sh" --local-only) ||
      die "no local base ref found; pass a base ref explicitly"
  fi
  base_sha=$(git rev-parse --verify --end-of-options "$base^{commit}") || die "invalid base ref: $base"

  # merge-tree writes objects and can execute configured external merge drivers.
  if git config --get-regexp '^merge\..*\.driver$' >/dev/null; then
    die "cannot scan read-only with an external merge driver configured"
  fi
  objects=$(git rev-parse --path-format=absolute --git-path objects)
  scratch=$(mktemp -d)
  # Expand the path when setting the trap, while the function's local is in scope.
  # shellcheck disable=SC2064
  trap "rm -rf -- $(printf '%q' "$scratch")" EXIT
  mkdir -p "$scratch/objects/info"
  printf '%s\n' "$objects" > "$scratch/objects/info/alternates"
  GIT_OBJECT_DIRECTORY="$scratch/objects" git merge-tree --write-tree --name-only --no-messages -z \
    "$base_sha" "$head" > "$scratch/merge" || rc=$?

  case "$rc" in
    0) state=clean ;;
    1) state=conflicts ;;
    *) printf 'could not preview the merge (git exit %s)\n' "$rc" >&2; return 1 ;;
  esac
  printf 'branch %s\nhead %s\nbase %s\nstatus %s\n' "$branch" "$head" "$base" "$state"
  if [ "$state" = conflicts ]; then
    {
      # The first NUL-delimited record is the result tree, followed by paths.
      IFS= read -r -d '' _
      report_paths conflict
    } < "$scratch/merge"
  fi
}

backup() {
  local ref timestamp
  read_head
  timestamp=$(date -u +%Y%m%dT%H%M%SZ)
  ref="refs/ssak/conflict-backup/$branch/$timestamp"
  # Require a new ref, even if two backups are attempted in the same second.
  git update-ref --no-deref "$ref" "$head" "" || die "could not create backup: $ref"
  printf 'backup %s %s\n' "$ref" "$head"
}

grep_markers() {
  local rc=0 markers='^(<{7,}|={7,}|>{7,})([[:space:]]|$)'
  git grep --no-color --no-textconv -a -l -z -E -e "$markers" "$@" -- || rc=$?
  [ "$rc" -le 1 ] || return "$rc"
}

check_resolved() {
  local unmerged markers
  unmerged=$(git ls-files -u -z | while IFS= read -r -d '' entry; do
    print_path unmerged "${entry#*$'\t'}"
  done | sort -u)
  markers=$({ grep_markers || exit "$?"; grep_markers --cached; } | report_paths marker | sort -u)
  if [ -n "$unmerged" ]; then printf '%s\n' "$unmerged"; fi
  if [ -n "$markers" ]; then printf '%s\n' "$markers"; fi
  [ -z "$unmerged$markers" ] || return 2
}

case "${1:-}" in
  scan) [ "$#" -le 2 ] || usage ;;
  backup|check-resolved) [ "$#" = 1 ] || usage ;;
  *) usage ;;
esac
script_dir=$(cd "$(dirname "$0")" && pwd)
root=$(git rev-parse --show-toplevel) || die "run this command in a Git worktree"
cd "$root"
case "$1" in
  scan) shift; scan "$@" ;;
  backup) backup ;;
  check-resolved) check_resolved ;;
esac
