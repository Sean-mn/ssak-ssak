#!/usr/bin/env bash
# Push a branch and open a draft PR on github.com for ssak-contrib, ssak-issue --pr or ssak-pr.
# Usage: open-pr.sh <path> <push-remote> <branch> <owner/repo> <base-branch> <title> <body-file> <approved-head> [--new-only|--contrib]
# Refuses (exit 2) the base or default branch, an unexpected push URL, or someone else's open PR.
# --contrib (or a legacy ssak/contrib-<n> branch) pushes to my fork for another owner's repo. Other branches push to the repo itself.
# --new-only requires a same-repo head and refuses any open PR from that head. Never force-pushes.
# Output: the PR URL.
# Requires: bash, git, gh signed in (gh auth login).
set -euo pipefail

path=${1:-}; remote=${2:-}; branch=${3:-}; repo=${4:-}; base=${5:-}; title=${6:-}; body=${7:-}; approved=${8:-}; mode=${9:-}
[[ "$repo" =~ ^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$ ]] && git check-ref-format --branch "$branch" >/dev/null 2>&1 &&
  git check-ref-format "refs/heads/$base" && [ -n "$title" ] && [ -f "$body" ] && [ -d "$path" ] &&
  [[ "$#:$mode" = 8: || "$#:$mode" = 9:--new-only || "$#:$mode" = 9:--contrib ]] ||
  { echo "usage: $0 <path> <push-remote> <branch> <owner/repo> <base-branch> <title> <body-file> <approved-head> [--new-only|--contrib]" >&2; exit 2; }
git -C "$path" show-ref -q --verify "refs/heads/$branch" || { echo "no local branch $branch" >&2; exit 2; }

body="$(cd "$(dirname "$body")" && pwd)/$(basename "$body")"  # absolute: gh runs from <path>
lc() { tr "A-Z" "a-z" <<<"$1"; }  # portable lowercase (macOS ships bash 3.2)
target="github.com/$repo"
me=$(gh api --hostname github.com user -q .login)
default=$(gh repo view "$target" --json defaultBranchRef -q .defaultBranchRef.name)
[ -n "$default" ] || { echo "refused: cannot verify the default branch of $repo" >&2; exit 2; }
[ "$branch" != "$base" ] && [ "$branch" != "$default" ] ||
  { echo "refused: $branch is the base or default branch" >&2; exit 2; }

head=$branch
push_repo=$repo
# In a repo's own checkout ssak-pr treats every local branch as a same-repo head.
if [[ "$mode" = --contrib || ( -z "$mode" && "$branch" =~ ^ssak/contrib-[1-9][0-9]*$ ) ]] &&
  [ "$(lc "${repo%%/*}")" != "$(lc "$me")" ]; then
  push_repo="$me/${repo#*/}"
  head="$me:$branch"
fi

actual_url=$(git -C "$path" remote get-url --push --all -- "$remote" 2>/dev/null) ||
  { echo "refused: cannot resolve push URL for $remote" >&2; exit 2; }
actual_url=$(lc "$actual_url"); actual_url=${actual_url%.git}
expected_repo=$(lc "$push_repo")
case "$actual_url" in
  "https://github.com/$expected_repo" | "git@github.com:$expected_repo" | "ssh://git@github.com/$expected_repo" | \
  "ssh://git@ssh.github.com:443/$expected_repo") ;;
  *) echo "refused: $remote must have exactly one push URL for github.com/$push_repo" >&2; exit 2 ;;
esac
if [ "$head" != "$branch" ]; then
  parent=$(gh repo view "github.com/$push_repo" --json parent -q '.parent.nameWithOwner // ""')
  [ "$(lc "$parent")" = "$(lc "$repo")" ] ||
    { echo "refused: $push_repo is not a fork of $repo" >&2; exit 2; }
fi

# An open PR from this head already: mine is reused, someone else's is not mine to push to
owner=${repo%%/*}; [[ "$head" != *:* ]] || owner=${head%%:*}
open=$(gh pr list -R "$target" --head "$branch" --state open --json url,author,headRepositoryOwner \
  -q "first(.[] | select((.headRepositoryOwner.login | ascii_downcase) == \"$(lc "$owner")\") | \"\(.url) \(.author.login)\")")
if [ -n "$open" ] && { [ "$mode" = --new-only ] || [ "$mode" = --contrib ]; }; then
  echo "refused: ${open%% *} is already open from $branch" >&2; exit 2
fi
if [ -n "$open" ] && [ "$(lc "${open#* }")" != "$(lc "$me")" ]; then
  echo "refused: ${open%% *} is ${open#* }'s open PR from $branch" >&2; exit 2
fi

current=$(git -C "$path" rev-parse --verify "refs/heads/$branch^{commit}")
[ "$approved" = "$current" ] || { echo "refused: $branch changed or approval SHA is invalid: approved $approved, current $current" >&2; exit 2; }
GIT_TERMINAL_PROMPT=0 git -C "$path" push -q --no-follow-tags -- "$remote" "$approved:refs/heads/$branch" >&2
# A push from a raw OID cannot establish tracking with -u.
git -C "$path" branch --set-upstream-to="$remote/$branch" -- "$branch" >&2 ||
  echo "pushed $approved but could not set the upstream for $branch" >&2
if [ -n "$open" ]; then echo "already open, pushed to it" >&2; echo "${open%% *}"; exit 0; fi
(cd "$path" && gh pr create -R "$target" --draft --base "$base" --head "$head" --title "$title" --body-file "$body")
