#!/usr/bin/env bash
# Read live source ranges and retrieve evidence from saved search or check output.
# Usage: bash read.sh range FILE FIRST LAST | new-log | search LOG FOCUS STATUS |
#        check LOG STATUS | find LOG LITERAL | checkpoint | resume | resume-hook
# search/check return the recorded command status. Invalid arguments exit 2.
# Requires: bash 3.2+, awk, git and standard Unix utilities.
set -euo pipefail
umask 077

die() { echo "context: $*" >&2; exit 2; }
git_dir() { git rev-parse --absolute-git-dir; }
worktree_status() {
  git status --short | awk 'NR <= 40 { print } END { if (NR > 40) print NR-40 " more status lines; inspect git status" }'
}
dir=$(cd "$(dirname "$0")" && pwd)
mode=${1:-}
[ "$#" -gt 0 ] && shift

case "$mode" in
  range)
    [ "$#" = 3 ] && [[ "$2" =~ ^[1-9][0-9]*$ && "$3" =~ ^[1-9][0-9]*$ ]] &&
      [ "$2" -le "$3" ] || die "range FILE FIRST LAST (inclusive, starting at 1)"
    [ -f "$1" ] || die "expected a regular file"
    awk -v first="$2" -v last="$3" '
      NR >= first { print NR ":" $0 }
      NR == last { exit }
      END { if (NR < first) exit 1 }
    ' < "$1"
    ;;
  new-log)
    [ "$#" = 0 ] || die "new-log takes no arguments"
    root=$(git_dir)
    mktemp "$root/ssak-output.XXXXXXXX"
    ;;
  search|check|find)
    case "$mode" in
      check) [ "$#" = 2 ] || die "check LOG STATUS"; focus=''; status=$2 ;;
      search) [ "$#" = 3 ] && [ -n "$2" ] || die "search LOG FOCUS STATUS"; focus=$2; status=$3 ;;
      find) [ "$#" = 2 ] && [ -n "$2" ] || die "find LOG LITERAL"; focus=$2; status=0 ;;
    esac
    [[ "$status" =~ ^(0|[1-9][0-9]?[0-9]?)$ ]] && [ "$status" -le 255 ] || die "invalid exit status"
    [ -f "$1" ] || die "expected a regular log file"
    bytes=$(wc -c < "$1")
    printf 'log %s\nbytes %d\n' "$1" "$bytes"
    if [ "$mode" != find ]; then printf 'exit %d\n' "$status"; fi
    if [ "$mode" != find ] && [ "$bytes" -le 16384 ]; then
      cat < "$1"
    else
      SSAK_FOCUS="$focus" awk -v mode="$mode" -v status="$status" -f "$dir/preview.awk" < "$1"
    fi
    exit "$status"
    ;;
  checkpoint)
    [ "$#" = 0 ] || die "checkpoint reads a short handoff note from stdin"
    root=$(git_dir)
    tmp=$(mktemp "$root/ssak-note.XXXXXXXX")
    trap 'rm -f -- "$tmp"' EXIT
    {
      printf 'HEAD '; git rev-parse --verify HEAD
      printf 'Branch '; git rev-parse --abbrev-ref HEAD
      printf 'Working tree at checkpoint\n'; worktree_status
      printf 'Worker note\n'; cat
    } > "$tmp"
    [ "$(wc -c < "$tmp")" -le 16384 ] || die "shorten the checkpoint to 16 KiB"
    mv -f -- "$tmp" "$root/ssak-context-note"
    ;;
  resume|resume-hook)
    [ "$#" = 0 ] || die "$mode takes no arguments"
    if ! root=$(git_dir 2>/dev/null); then
      [ "$mode" = resume-hook ] && exit 0
      die "resume needs the original worktree"
    fi
    [ -f "$root/ssak-context-note" ] || exit 0
    if [ "$mode" = resume-hook ]; then
      printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"This worktree has an ssak context checkpoint. Use the resume command from your worker brief before continuing the same assignment."}}'
    else
      cat < "$root/ssak-context-note"
      printf '\nCurrent HEAD '; git rev-parse --verify HEAD
      printf 'Current branch '; git rev-parse --abbrev-ref HEAD
      printf 'Current working tree\n'; worktree_status
    fi
    ;;
  *) die "expected range, new-log, search, check, find, checkpoint or resume" ;;
esac
