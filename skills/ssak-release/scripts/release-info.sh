#!/usr/bin/env bash
# Report release inputs for the current worktree without changing it.
# Usage: release-info.sh [since-ref]
# Output: branch, dirty, last_tag, version_file, release_doc and commit records (key value).
# With no override or reachable semver tag, report up to 20 recent commits.
# Exit 2: invalid arguments, ref, or worktree.
# Requires: bash, git.
set -euo pipefail

refuse() { printf '%s\n' "$1" >&2; exit 2; }
[ "$#" -le 1 ] || refuse "usage: release-info.sh [since-ref]"
[ "$(git rev-parse --is-inside-work-tree 2>/dev/null)" = true ] ||
  refuse "release-info.sh needs a git worktree"
cd "$(git rev-parse --show-toplevel)"

since=''
if [ "$#" -eq 1 ]; then
  [ -n "$1" ] || refuse "since-ref is empty"
  since=$(git rev-parse --verify --quiet --end-of-options "$1^{commit}") ||
    refuse "since-ref is not a commit: $1"
fi

branch=$(git symbolic-ref --quiet --short HEAD) || branch=HEAD
status=$(git --no-optional-locks -c core.fsmonitor=false status --porcelain --untracked-files=all --ignore-submodules=none)
dirty=no
[ -z "$status" ] || dirty=yes

# Match actual semver tags, so unrelated tags cannot hide the nearest release.
number='(0|[1-9][0-9]*)'
pre="($number|[0-9]*[A-Za-z-][0-9A-Za-z-]*)"
semver="^v?${number}[.]${number}[.]$number(-$pre([.]$pre)*)?([+][0-9A-Za-z-]+([.][0-9A-Za-z-]+)*)?$"
tags=$(git tag --list)
matches=()
while IFS= read -r tag; do
  if [[ "$tag" =~ $semver ]]; then matches+=(--match "$tag"); fi
done <<< "$tags"

last_tag=none
if git rev-parse --verify --quiet HEAD >/dev/null; then
  if [ -n "${matches[0]:-}" ]; then
    last_tag=$(git describe --tags --abbrev=0 "${matches[@]}" HEAD 2>/dev/null) || last_tag=none
  fi
  if [ -z "$since" ] && [ "$last_tag" != none ]; then
    since=$(git rev-parse --verify "refs/tags/$last_tag^{commit}")
  fi
  if [ -n "$since" ]; then log_range=("$since..HEAD"); else log_range=(-n 20 HEAD); fi
  commits=$(git --no-pager log --no-color --no-notes --no-show-signature --format='commit %h %s' "${log_range[@]}" --)
else
  commits=''
fi

printf 'branch %s\ndirty %s\nlast_tag %s\n' "$branch" "$dirty" "$last_tag"
for path in package.json pyproject.toml Cargo.toml .claude-plugin/plugin.json \
  .codex-plugin/plugin.json .antigravity-plugin/plugin.json; do
  if [ -f "$path" ]; then printf 'version_file %s\n' "$path"; fi
done
for path in docs/releasing.md CHANGELOG.md .github/workflows/*release* .github/release-notes.sh; do
  if [ -f "$path" ]; then printf 'release_doc %s\n' "$path"; fi
done
if [ -n "$commits" ]; then printf '%s\n' "$commits"; fi
