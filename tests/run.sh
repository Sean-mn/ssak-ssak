#!/usr/bin/env bash
# Tests for the skill scripts in a throwaway git repo (local bare origin, no network).
# The tests marked (gh jq) run through gh's own jq and are skipped when gh is not logged in.
#   bash tests/run.sh
set -uo pipefail

skills="$(cd "$(dirname "$0")/.." && pwd)/skills"
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) rules_python=python ;;
  *) rules_python=python3 ;;
esac
"$rules_python" "$(dirname "$0")/project_rules.py" || exit 1
fails=0
check() {  # check <name> <expected> <actual>
  if [ "$2" = "$3" ]; then echo "ok   $1"; else
    echo "FAIL $1"; printf '  expected: %s\n  actual:   %s\n' "$2" "$3"; fails=$((fails + 1)); fi
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Isolate from the user's git config (signing, hooks, default branch)
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$tmp/gitconfig"
printf '[user]\n\tname = t\n\temail = t@t\n[init]\n\tdefaultBranch = main\n' > "$GIT_CONFIG_GLOBAL"
# gh stub keeps tests offline: pr-worktree.sh gets the local origin as the PR's repo and STUB_PR as
# the PR's "<isCrossRepository> <author>" (I am "me"); cleanup.sh's PR lookup fails
mkdir "$tmp/bin" && cat > "$tmp/bin/gh" <<EOF
#!/bin/sh
case "\$1 \$2" in
  "repo view") echo "$tmp/origin.git" ;;
  "pr view") echo "\${STUB_PR:-false me}" ;;
  "api user") echo me ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$tmp/bin/gh"
offline() { PATH="$tmp/bin:$PATH" "$@"; }

# Regex characters and non-ASCII in the path: cleanup.sh once broke on "(x86)"
repo="$tmp/a (x86) 문서/repo"
git init -q --bare "$tmp/origin.git"
git clone -q "$tmp/origin.git" "$repo" 2>/dev/null
cd "$repo" || exit 1
git commit -q --allow-empty -m init && git push -q origin main 2>/dev/null
git remote set-head origin -a >/dev/null
root=$(git rev-parse --show-toplevel)
wt="$root/.claude/worktrees"

echo "# shared context reader"
bash "$skills/../tests/context.sh" || fails=$((fails + 1))

echo "# base-branch.sh"
check "default branch" "origin/main" "$(bash "$skills/ssak-issue/scripts/base-branch.sh")"

fetch_head=$(git rev-parse --git-path FETCH_HEAD)
printf 'unchanged\n' > "$fetch_head"
check "local-only base branch" "origin/main" "$(bash "$skills/ssak-issue/scripts/base-branch.sh" --local-only)"
check "local-only leaves FETCH_HEAD untouched" "unchanged" "$(cat "$fetch_head")"
bash "$skills/ssak-issue/scripts/base-branch.sh" --unknown >/dev/null 2>&1
check "base-branch rejects unknown option" "2" "$?"

echo "# conflict-prep.sh"
conflict_script="$skills/ssak-conflict/scripts/conflict-prep.sh"
conflict_repo="$tmp/a (x86) 문서/conflict"
conflict_path="src/shared file 문서.txt"
git init -q "$conflict_repo"
(
  cd "$conflict_repo" || exit 1
  mkdir src
  echo common > "$conflict_path"
  git add -- "$conflict_path" && git commit -qm common
  git switch -qc release
  echo base > release.txt
  git add release.txt && git commit -qm release
  git switch -q main
  git switch -qc feat/conflict
  echo feature > "$conflict_path"
  git commit -qam feature
  git switch -q main
  echo base > "$conflict_path"
  git commit -qam base
  git remote add origin "$tmp/origin.git"
  git update-ref refs/remotes/origin/main main
  git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
  git switch -q feat/conflict
) || exit 1
conflict_prep() { (cd "$conflict_repo" && bash "$conflict_script" "$@"); }
conflict_exit() { conflict_prep "$@" >/dev/null 2>&1; echo "$?"; }
conflict_head=$(git -C "$conflict_repo" rev-parse HEAD)
conflict_base=$(git -C "$conflict_repo" rev-parse main)
before_objects=$(git -C "$conflict_repo" count-objects -v)
check "scan predicts a clean merge" "branch feat/conflict
head $conflict_head
base release
status clean" "$(conflict_prep scan release)"
check "scan detects conflicts in the local default base" "branch feat/conflict
head $conflict_head
base origin/main
status conflicts
conflict $conflict_path" "$(conflict_prep scan)"
check "scan leaves HEAD unchanged" "$conflict_head" "$(git -C "$conflict_repo" rev-parse HEAD)"
check "scan leaves the worktree and index clean" "" "$(git -C "$conflict_repo" status --porcelain)"
check "scan leaves the local object store unchanged" "$before_objects" "$(git -C "$conflict_repo" count-objects -v)"
check "scan skips fetching" "$conflict_base" "$(git -C "$conflict_repo" rev-parse origin/main)"
check "scan refuses an invalid base ref" "2" "$(conflict_exit scan --unknown)"
unrelated=$(git -C "$conflict_repo" commit-tree -m unrelated 'HEAD^{tree}')
check "scan distinguishes a failed preview from conflicts" "1" "$(conflict_exit scan "$unrelated")"

echo untracked > "$conflict_repo/untracked"
check "scan refuses an untracked file" "2" "$(conflict_exit scan main)"
git -C "$conflict_repo" add untracked
check "scan refuses staged changes" "2" "$(conflict_exit scan main)"
git -C "$conflict_repo" rm -qf -- untracked
git -C "$conflict_repo" switch -q --detach
check "scan refuses detached HEAD" "2" "$(conflict_exit scan main)"
git -C "$conflict_repo" switch -q main
check "scan refuses a protected branch" "2" "$(conflict_exit scan release)"
git -C "$conflict_repo" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/release
git -C "$conflict_repo" update-ref refs/remotes/origin/release release
git -C "$conflict_repo" switch -q release
check "scan refuses a custom default branch" "2" "$(conflict_exit scan main)"
git -C "$conflict_repo" switch -q feat/conflict
git -C "$conflict_repo" config merge.example.driver 'exit 1'
check "scan refuses an external merge driver" "2" "$(conflict_exit scan main)"
git -C "$conflict_repo" config --unset merge.example.driver

backup_line=$(conflict_prep backup)
read -r backup_key backup_ref backup_sha <<< "$backup_line"
check "backup prints its ref and SHA" "backup refs/ssak/conflict-backup/feat/conflict/ $conflict_head" \
  "$backup_key ${backup_ref%/*}/ $backup_sha"
check "backup ref ends with a UTC timestamp" "yes" \
  "$(if [[ "${backup_ref##*/}" =~ ^[0-9]{8}T[0-9]{6}Z$ ]]; then echo yes; fi)"
check "backup ref points to the original HEAD" "$conflict_head" "$(git -C "$conflict_repo" rev-parse "$backup_ref")"
check "check-resolved passes before the merge" "0" "$(conflict_exit check-resolved)"
git -C "$conflict_repo" merge --no-commit main >/dev/null 2>&1
check "fixture merge conflicts" "1" "$?"
check "check-resolved lists unmerged paths and markers" "unmerged $conflict_path
marker $conflict_path
2" "$(conflict_prep check-resolved; echo "$?")"
printf 'base and feature\n' > "$conflict_repo/$conflict_path"
check "check-resolved refuses an unstaged resolution" "unmerged $conflict_path
2" "$(conflict_prep check-resolved; echo "$?")"
git -C "$conflict_repo" add -- "$conflict_path"
printf '<<<<<<< HEAD\nbase\n=======\nfeature\n>>>>>>> main\n' > "$conflict_repo/$conflict_path"
check "check-resolved catches markers in tracked working-tree files" "marker $conflict_path
2" "$(conflict_prep check-resolved; echo "$?")"
git -C "$conflict_repo" add -- "$conflict_path"
printf 'base and feature\n' > "$conflict_repo/$conflict_path"
check "check-resolved catches staged markers after the working file is fixed" "marker $conflict_path
2" "$(conflict_prep check-resolved; echo "$?")"
git -C "$conflict_repo" add -- "$conflict_path"
check "check-resolved passes on a staged resolution" "0" "$(conflict_exit check-resolved)"
check "scan refuses a resolved merge in progress" "2" "$(conflict_exit scan main)"

echo "# verify-preflight.sh"
preflight="$skills/ssak-issue/scripts/verify-preflight.sh"
preflight_repo="$tmp/preflight-base"
preflight_tree="$tmp/a (x86) 문서/preflight worktree"
git clone -q "$tmp/origin.git" "$preflight_repo" &&
  printf '%s\n' 'console.log("existing");' 'const value = 0;' 'debugger;' > "$preflight_repo/shared file.js" &&
  git -C "$preflight_repo" add . &&
  git -C "$preflight_repo" commit -qm base &&
  git -C "$preflight_repo" push -q origin HEAD:refs/heads/preflight-base 2>/dev/null &&
  git -C "$preflight_repo" branch feat/stacked-base &&
  git -C "$preflight_repo" worktree add -qb preflight-change "$preflight_tree" || exit 1
preflight_head=$(git -C "$preflight_tree" rev-parse HEAD)
check "preflight passes with a local stacked base" "head $preflight_head
merge-conflict none
diff-stat files=0 insertions=0 deletions=0
debug-leftovers none
support-floor-files none
0" "$(bash "$preflight" "$preflight_tree" feat/stacked-base "$preflight_head"; echo "$?")"
check "preflight refuses a mismatched head" "head $preflight_head
2" "$(bash "$preflight" "$preflight_tree" origin/preflight-base bad-head 2>/dev/null; echo "$?")"
preflight_git=$(command -v git)
mkdir "$tmp/preflight-bin"
cat > "$tmp/preflight-bin/git" <<'EOF'
#!/bin/sh
for arg do
  [ "$arg" != --write-tree ] || exit 129
done
exec "$PREFLIGHT_GIT" "$@"
EOF
chmod +x "$tmp/preflight-bin/git"
check "preflight skips conflict detection on older Git" "merge-conflict skipped:merge-tree-unsupported
diff-stat files=0 insertions=0 deletions=0" \
  "$(PREFLIGHT_GIT="$preflight_git" PATH="$tmp/preflight-bin:$PATH" \
     bash "$preflight" "$preflight_tree" feat/stacked-base | grep -E '^(merge-conflict|diff-stat) ')"

cat > "$preflight_tree/shared file.js" <<'EOF'
console.log("existing");
const value = 1;
console.log(value);
debugger;
// TODO: remove this
// TODO(owner/repo#12): keep this
// TODO: see https://github.com/owner/repo/issues/12
// TODO(PROJ-42): keep this
// FIXME: remove this
pdb.set_trace()
println!("debug");
if (trace) debugger;
EOF
printf '{}\n' > "$preflight_tree/package.json"
printf '22\n' > "$preflight_tree/.nvmrc"
git -C "$preflight_tree" add . && git -C "$preflight_tree" commit -qm change || exit 1
printf 'untracked\n' > "$preflight_tree/pyproject.toml"
printf 'local edit\n' >> "$preflight_tree/shared file.js"
for state in unstaged staged; do
  if [ "$state" = staged ]; then git -C "$preflight_tree" add -- 'shared file.js'; fi
  dirty_out=$(bash "$preflight" "$preflight_tree" feat/stacked-base 2>&1)
  check "preflight refuses $state changes" "2" "$?"
  check "preflight identifies $state path" "shared file.js" "$(grep -o 'shared file.js' <<<"$dirty_out")"
done
git -C "$preflight_tree" restore --source=HEAD --staged --worktree -- 'shared file.js'
printf '%s\n' 'console.log("existing");' 'const value = 2;' 'debugger;' > "$preflight_repo/shared file.js"
git -C "$preflight_repo" commit -qam 'update base' &&
  git -C "$preflight_repo" push -q "$tmp/origin.git" HEAD:refs/heads/preflight-base 2>/dev/null || exit 1
preflight_head=$(git -C "$preflight_tree" rev-parse HEAD)
out=$(bash "$preflight" "$preflight_tree" origin/preflight-base)
check "preflight finds a conflict after fetching the remote base" "merge-conflict conflict:shared file.js" \
  "$(grep '^merge-conflict ' <<<"$out")"
check "preflight reports committed changes and root support files" "head $preflight_head
diff-stat files=3 insertions=12 deletions=1
support-floor-files .nvmrc package.json" "$(grep -E '^(head|diff-stat|support-floor-files) ' <<<"$out")"
check "preflight reports debug leftovers on added lines only" 'debug-leftovers shared file.js:3 console.log(value);
debug-leftovers shared file.js:5 // TODO: remove this
debug-leftovers shared file.js:9 // FIXME: remove this
debug-leftovers shared file.js:10 pdb.set_trace()
debug-leftovers shared file.js:11 println!("debug");
debug-leftovers shared file.js:12 if (trace) debugger;' "$(grep '^debug-leftovers ' <<<"$out")"
git -C "$preflight_repo" remote set-url origin "$tmp/missing-origin.git"
check "preflight uses the cached diff if the fetch fails" "merge-conflict skipped:fetch-failed
diff-stat files=3 insertions=12 deletions=1" \
  "$(bash "$preflight" "$preflight_tree" refs/remotes/origin/preflight-base | grep -E '^(merge-conflict|diff-stat) ')"

echo "# make-worktrees.sh"
out=$(bash "$skills/ssak-issue/scripts/make-worktrees.sh" 3 2 3 2>&1)
check "sorted, deduped" "base origin/main
issue 2 ssak/issue-2 $wt/ssak-issue-2
issue 3 ssak/issue-3 $wt/ssak-issue-3" "$out"
check "rerun reuses" "$out" "$(bash "$skills/ssak-issue/scripts/make-worktrees.sh" 2 3 2>&1)"
check "excluded once" "1" "$(grep -cxF '.claude/worktrees/' "$(git rev-parse --git-common-dir)/info/exclude")"
check "main checkout clean" "" "$(git status --porcelain)"
bash "$skills/ssak-issue/scripts/make-worktrees.sh" abc >/dev/null 2>&1
check "rejects non-number" "2" "$?"

echo "# digest.sh"
digest="$skills/ssak-digest/scripts/digest.sh"
git -C "$wt/ssak-issue-2" commit -q --allow-empty -m 'local digest work'
authored=$(git -C "$wt/ssak-issue-2" rev-parse HEAD)
GIT_AUTHOR_NAME=Other GIT_AUTHOR_EMAIL=other@example.org \
  git -C "$wt/ssak-issue-2" commit -q --allow-empty -m 'other author'
out=$(offline bash "$digest")
check "digest defaults to configured author and week" "author t <t@t>
since 7 days ago" "$(printf '%s\n' "$out" | head -2)"
check "digest finds authored work on other branches" "local digest work" \
  "$(printf '%s\n' "$out" | awk -v sha="$authored" '$1 == "commit" && $2 == sha { print $5, $6, $7 }')"
check "digest excludes other author" "" "$(printf '%s\n' "$out" | grep 'other author')"
check "digest marks local-only commit" "unpushed $authored" "$(printf '%s\n' "$out" | grep '^unpushed ')"
check "digest offline" "gh skipped" "$(printf '%s\n' "$out" | grep '^gh ')"
check "digest lists worktree with spaces" "worktree refs/heads/ssak/issue-2 active $wt/ssak-issue-2" \
  "$(printf '%s\n' "$out" | grep '^worktree refs/heads/ssak/issue-2 ')"
check "digest lists ssak branches" "ssak-branch refs/heads/ssak/issue-2" \
  "$(printf '%s\n' "$out" | grep '^ssak-branch refs/heads/ssak/issue-2$')"
check "digest honors custom cutoff" "" "$(offline bash "$digest" '2099-01-01' | grep '^commit ')"
git -C "$wt/ssak-issue-2" reset --hard -q HEAD~2

echo "# pr-worktree.sh"
review="$skills/ssak-review/scripts/pr-worktree.sh"
pr=$(git commit-tree -m pr "HEAD^{tree}")
git push -q origin "$pr:refs/pull/7/head" 2>/dev/null
check "checks out PR head" "$pr $wt/ssak-review-7
fork no me" "$(offline bash "$review" 7 2>&1)"
check "someone else's fork" "fork yes them" "$(STUB_PR='true them' offline bash "$review" 7 2>&1 | tail -1)"
check "my own fork" "fork no me" "$(STUB_PR='true me' offline bash "$review" 7 2>&1 | tail -1)"
pr=$(git commit-tree -p "$pr" -m pr2 "HEAD^{tree}")
git push -q origin "$pr:refs/pull/7/head" 2>/dev/null
offline bash "$review" 7 >/dev/null 2>&1
check "rerun moves to new head" "$pr" "$(git -C "$wt/ssak-review-7" rev-parse HEAD)"
check "main checkout still clean" "" "$(git status --porcelain)"
offline bash "$review" abc >/dev/null 2>&1
check "rejects non-number" "2" "$?"
pr8=$(git commit-tree -m pr8 "HEAD^{tree}")
git push -q origin "$pr8:refs/pull/8/head" 2>/dev/null
pr7=$(git commit-tree -p "$pr" -m pr3 "HEAD^{tree}")
git push -q origin "$pr7:refs/pull/7/head" 2>/dev/null
offline bash "$review" 7 >/dev/null 2>&1 & offline bash "$review" 8 >/dev/null 2>&1 & wait
check "parallel runs check out their own heads" "$pr7 $pr8" \
  "$(git -C "$wt/ssak-review-7" rev-parse HEAD) $(git -C "$wt/ssak-review-8" rev-parse HEAD)"
check "leaves no fetch refs behind" "" "$(git for-each-ref refs/ssak/)"
git worktree remove "$wt/ssak-review-8"

echo "# cleanup.sh"
cleanup="$skills/ssak-clean-up/scripts/cleanup.sh"
check "scan" "issue-2 SAFE wt=$wt/ssak-issue-2 branch=ssak/issue-2 | nothing to lose
issue-3 SAFE wt=$wt/ssak-issue-3 branch=ssak/issue-3 | nothing to lose
review-7 SAFE wt=$wt/ssak-review-7 branch=- | nothing to lose" "$(offline bash "$cleanup" scan)"

echo x > "$wt/ssak-issue-3/f"
check "dirty is risky" "issue-3 RISKY wt=$wt/ssak-issue-3 branch=ssak/issue-3 | uncommitted changes in worktree" \
  "$(offline bash "$cleanup" scan | grep '^issue-3')"
git -C "$wt/ssak-issue-3" add f && git -C "$wt/ssak-issue-3" commit -qm f
check "unpushed is risky" "issue-3 RISKY wt=$wt/ssak-issue-3 branch=ssak/issue-3 | 1 commit(s) not on any remote" \
  "$(offline bash "$cleanup" scan | grep '^issue-3')"

check "remove safe" "removed issue-2
removed review-7" "$(offline bash "$cleanup" remove issue-2 review-7)"
check "worktree and branch gone" "" "$(git branch --list ssak/issue-2; git worktree list | grep -E 'ssak-(issue-2|review-7)')"
check "risky needs --force" "skip (needs --force): issue-3 RISKY wt=$wt/ssak-issue-3 branch=ssak/issue-3 | 1 commit(s) not on any remote" \
  "$(offline bash "$cleanup" remove issue-3)"
check "keep-branch only checks worktree" "removed issue-3 worktree (kept branch)" \
  "$(offline bash "$cleanup" remove --keep-branch issue-3)"
check "kept branch still risky" "issue-3 RISKY wt=- branch=ssak/issue-3 | 1 commit(s) not on any remote" \
  "$(offline bash "$cleanup" scan)"
check "force removes" "removed issue-3" "$(offline bash "$cleanup" remove --force issue-3)"
check "nothing left" "nothing to clean" "$(offline bash "$cleanup" scan)"
check "ignores non-ssak ids" "skip main: not an ssak id" "$(offline bash "$cleanup" remove main)"
mkdir -p "$wt" && echo b > "$wt/ssak-issue-9.brief.md" && echo r > "$wt/ssak-issue-9.report.md" && echo x > "$wt/ssak-issue-9.notes.md"
check "scans leftover handoff files" "issue-9 SAFE wt=- branch=- | handoff files: brief, report" "$(offline bash "$cleanup" scan)"
check "keep-branch keeps handoff files" "skip issue-9: not found" "$(offline bash "$cleanup" remove --keep-branch issue-9)"
check "removes handoff files" "removed issue-9" "$(offline bash "$cleanup" remove issue-9)"
check "only the handoff files" "$wt/ssak-issue-9.notes.md" "$(ls "$wt"/ssak-issue-9.*)"
rm -f "$wt/ssak-issue-9.notes.md"
check "nothing left again" "nothing to clean" "$(offline bash "$cleanup" scan)"

echo "# make-worktrees.sh, project branch names"
out=$(bash "$skills/ssak-issue/scripts/make-worktrees.sh" 4:feat/4-x 2>&1)
check "named branch" "base origin/main
issue 4 feat/4-x $wt/ssak-issue-4" "$out"
check "rerun reports the worktree's branch" "$out" "$(bash "$skills/ssak-issue/scripts/make-worktrees.sh" 4 2>&1)"
bash "$skills/ssak-issue/scripts/make-worktrees.sh" 5:bad..name >/dev/null 2>&1
check "rejects bad branch name" "2" "$?"
check "keep-branch keeps named branch" "removed issue-4 worktree (kept branch)
feat/4-x" "$(offline bash "$cleanup" remove --keep-branch issue-4; git branch --list --format='%(refname:short)' feat/4-x)"
check "scans kept named branch" "issue-4 SAFE wt=- branch=feat/4-x | nothing to lose" "$(offline bash "$cleanup" scan)"
check "removes kept named branch" "removed issue-4" "$(offline bash "$cleanup" remove issue-4)"

echo "# base-branch.sh, develop-like"
git branch -q develop
check "develop with nothing new is skipped" "origin/main" "$(bash "$skills/ssak-issue/scripts/base-branch.sh")"
git branch -q -f develop "$(git commit-tree -p HEAD -m dev "HEAD^{tree}")"
check "local develop" "develop" "$(bash "$skills/ssak-issue/scripts/base-branch.sh")"
git push -q origin develop 2>/dev/null
check "remote develop first" "origin/develop" "$(bash "$skills/ssak-issue/scripts/base-branch.sh")"

echo "# release-info.sh"
releaseinfo="$skills/ssak-release/scripts/release-info.sh"
release_repo="$tmp/release repo"
git init -q "$release_repo"
release_git() { git -C "$release_repo" "$@"; }
release_info() { (cd "$release_repo" && bash "$releaseinfo" "$@"); }
release_git commit -q --allow-empty -m "initial release"
initial=$(release_git log -1 --format=%h)
check "release info without a tag" "branch main
dirty no
last_tag none
commit $initial initial release" "$(release_info)"

release_git tag v1.2.3
mkdir -p "$release_repo"/{docs,.github/workflows,.claude-plugin,.codex-plugin,.antigravity-plugin}
touch "$release_repo"/{package.json,pyproject.toml,Cargo.toml,.claude-plugin/plugin.json,.codex-plugin/plugin.json,.antigravity-plugin/plugin.json}
touch "$release_repo"/{docs/releasing.md,CHANGELOG.md,.github/workflows/release.yml,.github/workflows/ci.yml,.github/release-notes.sh}
release_git add .
release_git commit -qm "feat: add release files"
feature=$(release_git log -1 --format=%h)
release_git tag nightly
release_git tag v1.2.04
release_git commit -q --allow-empty -m "fix: correct release notes"
fix=$(release_git log -1 --format=%h)
release_files="version_file package.json
version_file pyproject.toml
version_file Cargo.toml
version_file .claude-plugin/plugin.json
version_file .codex-plugin/plugin.json
version_file .antigravity-plugin/plugin.json
release_doc docs/releasing.md
release_doc CHANGELOG.md
release_doc .github/workflows/release.yml
release_doc .github/release-notes.sh"
check "release info reports files and commits since the semver tag" "branch main
dirty no
last_tag v1.2.3
$release_files
commit $fix fix: correct release notes
commit $feature feat: add release files" "$(release_info)"

echo untracked > "$release_repo/untracked"
check "release info reports dirty and honors a since-ref from a subdirectory" "branch main
dirty yes
last_tag v1.2.3
$release_files
commit $fix fix: correct release notes" \
  "$(cd "$release_repo/docs" && bash "$releaseinfo" HEAD~1)"
release_info --bad-ref >/dev/null 2>&1
check "release info rejects invalid refs" "2" "$?"

echo "# release-notes.sh"
notes="$skills/../.github/release-notes.sh"
git tag v0.0.1
for m in "feat(x): add a" "fix: b" "docs: c"; do git commit -q --allow-empty -m "$m"; done
out=$(bash "$notes" v0.0.2)
check "grouped by type" "### Features
- add a
### Fixes
- b
### Other
- docs: c" "$(awk '/^## Update/ { exit } /^(###|-) /' <<<"$out" | sed -E 's/ \([0-9a-f]+\)$//')"
check "compare link" "**Full Changelog**: https://github.com/Sean-mn/ssak-ssak/compare/v0.0.1...v0.0.2" "$(grep 'Full Changelog' <<<"$out")"
git tag -d v0.0.1 >/dev/null
check "first release link" "**Full Changelog**: https://github.com/Sean-mn/ssak-ssak/commits/v0.0.2" \
  "$(bash "$notes" v0.0.2 | grep 'Full Changelog')"

echo "# pr-title.sh"
title="$skills/../.github/pr-title.sh"
t() { bash "$title" "$@" >/dev/null 2>&1; echo $?; }
check "type title" "0" "$(t "feat(review): add x" 0.9.0 0.9.0)"
check "release title" "0" "$(t "release v0.10.0: multi-pr review, shared agents" 0.9.0 0.10.0)"
check "unknown type" "1" "$(t "feature: add x" 0.9.0 0.9.0)"
check "uppercase release" "1" "$(t "release v0.10.0: Multi-PR review" 0.9.0 0.10.0)"
check "release title, other version" "1" "$(t "release v0.10.1: x" 0.9.0 0.10.0)"
check "release without bump" "1" "$(t "release v0.9.0: x" 0.9.0 0.9.0)"
check "bump outside a release" "1" "$(t "chore: release 0.10.0" 0.9.0 0.10.0)"

# gh stub for the scripts that talk to GitHub: answers from env, logs pr create's args
mkdir "$tmp/bin2" && cat > "$tmp/bin2/gh" <<'EOF'
#!/bin/sh
case "$*" in
  "api user"* | "api --hostname github.com user"*) echo me ;;
  "repo view --json nameWithOwner --jq .nameWithOwner") echo other/repo ;;
  "api graphql --paginate -f owner=other -f name=repo -F n="*)
    case "$9" in
      n=21) printf '%s\n' 'pr OPEN ready mine head abc base main mergeable MERGEABLE merge_state CLEAN review APPROVED https://github.com/other/repo/pull/21' 'head_ref feat/ready' 'thread_page 0 0' ;;
      n=22) printf '%s\n' 'pr OPEN draft by them head def base release mergeable CONFLICTING merge_state DIRTY review CHANGES_REQUESTED https://github.com/other/repo/pull/22' 'head_ref feat/blocked' 'thread_page 2 1' 'thread_page 1 2' ;;
      n=23) printf '%s\n' 'pr CLOSED ready mine head ghi base main mergeable UNKNOWN merge_state UNKNOWN review NONE https://github.com/other/repo/pull/23' 'head_ref feat/closed' 'thread_page 0 1' ;;
      n=24) printf '%s\n' 'pr OPEN ready mine head jkl base main mergeable UNKNOWN merge_state UNKNOWN review NONE https://github.com/other/repo/pull/24' 'head_ref feat/unavailable' 'thread_page 0 0' ;;
      *) exit 1 ;;
    esac ;;
  "pr checks https://github.com/other/repo/pull/"*" --json name,bucket,link --jq "*)
    case "$3" in
      */21) echo 'checks pass=2 fail=0 cancel=0 pending=0' ;;
      */22) printf '%s\n' 'checks pass=1 fail=1 cancel=1 pending=1' 'failing test suite | https://github.com/other/repo/actions/runs/12/job/34' 'failing cancelled job | -' 'pending lint (Windows)' ;;
      */23) echo "no checks reported on the 'feat/closed' branch" >&2; exit 1 ;;
      */24) echo 'HTTP 403: checks are unavailable' >&2; exit 1 ;;
      *) exit 1 ;;
    esac ;;
  "repo view me/"* | "repo view github.com/me/"*) echo "${STUB_PARENT:-other/repo}" ;;
  "repo view"*) echo "${STUB_DEFAULT_BRANCH:-main}" ;;
  "repo set-default"*) ;;
  "label list"*) printf '%s' "${STUB_LABELS:-}" ;;
  "pr view"*) echo "$STUB_HEAD" ;;
  "pr create"*) echo "$*" > "$STUB_LOG"; echo https://github.com/other/repo/pull/9 ;;
  "pr list"*) printf '%s' "${STUB_OPEN_PR:-}" ;;
  "api graphql --paginate"*'reviews(first: 100, after: $endCursor)'*) printf '%s' "${STUB_PRIOR_REVIEWS:-}" ;;
  "api graphql --paginate"*'reviewThreads(first: 100, after: $endCursor)'*) printf '%s' "${STUB_PRIOR_THREADS:-}" ;;
  "api graphql"*pullRequest*) printf '%s\n' "${STUB_GRAPHQL:-none}" ;;
  *"-X POST"*) echo "$*" >> "${STUB_POSTS:-/dev/null}"; echo https://github.com/o/r/pull/7#pullrequestreview-1 ;;
  "api repos/other/repo/contents/"*".md"*) echo "rule text" ;;
  "api repos/other/repo/contents/"*) printf '%s\n' "${STUB_CONTENTS:-}" ;;
  "api repos/"*"/files"*) printf '%s\n' "${STUB_HUNKS:-}" ;;
  "api repos/"*) echo "$STUB_REVIEWS" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$tmp/bin2/gh"
stub() { PATH="$tmp/bin2:$PATH" "$@"; }
export STUB_HEAD=abc123 STUB_REVIEWS='' STUB_LOG="$tmp/pr-create.log"

echo "# post-review.sh"
post="$skills/ssak-review/scripts/post-review.sh"
p="$tmp/payload.json"; p2="$tmp/payload2.json"; pb="$tmp/body.json"
STUB_HUNKS=$(printf 'a\t1\t5\nb c\t10\t12'); export STUB_HUNKS
pr7() { : > "$STUB_POSTS"; stub bash "$post" 7 "$@" 2>/dev/null; echo "$?"; }
export STUB_POSTS="$tmp/posts.log"
comment() { printf '{"commit_id": "abc123", "event": "COMMENT", "comments": [{"path": "%s", "line": %s, "side": "RIGHT", "body": "say \\"event\\": \\"APPROVE\\""}]}' "$1" "$2"; }
comment a 1 > "$p"; comment "b c" 12 > "$p2"
printf '{"commit_id": "abc123", "event": "COMMENT", "body": "summary"}' > "$pb"
check "posts one review per payload, in order" "https://github.com/o/r/pull/7#pullrequestreview-1
https://github.com/o/r/pull/7#pullrequestreview-1
https://github.com/o/r/pull/7#pullrequestreview-1
0" "$(pr7 "$p" "$p2" "$pb")"
check "posted each payload" "3" "$(grep -c -- '-X POST --input' "$STUB_POSTS")"
check "refuses a line off the diff, posts nothing" "2
0" "$(comment a 6 > "$p2"; pr7 "$p" "$p2"; grep -c . "$STUB_POSTS")"
check "refuses a path not in the diff" "2" "$(comment z 1 > "$p2"; pr7 "$p2")"
printf '{"commit_id": "abc123", "event": "COMMENT", "comments": [{"path": "a", "line": 1, "side": "RIGHT", "body": "x"}, {"path": "a", "line": 2, "side": "RIGHT", "body": "y"}]}' > "$p2"
check "refuses two comments in one payload" "2" "$(pr7 "$p2")"
printf '{"commit_id": "abc123", "event": "COMMENT", "comments": [{"path": "a", "line": 1, "side": "LEFT", "body": "x"}]}' > "$p2"
check "refuses side LEFT" "2" "$(pr7 "$p2")"
printf '{"commit_id": "abc123", "event": "COMMENT", "body": ""}' > "$p2"
check "refuses no comment and no body" "2" "$(pr7 "$p2")"
printf '{"commit_id": "abc123", "event": "APPROVE", "body": "x"}' > "$p2"
check "refuses APPROVE" "2" "$(pr7 "$p2")"
printf '{"commit_id": "abc123", "event": "COMMENT", "event": "REQUEST_CHANGES", "body": "x"}' > "$p2"
check "refuses two events" "2" "$(pr7 "$p2")"
printf '{"commit_id": "old", "event": "COMMENT", "body": "x"}' > "$p2"
check "refuses a stale head" "2" "$(pr7 "$p2")"
check "one bad payload stops them all" "2" "$(pr7 "$p" "$p2")"
check "refuses no payload" "2" "$(pr7)"
check "refuses a second review of the head" "2" "$(STUB_REVIEWS=https://x pr7 "$pb")"

echo "# review-scope.sh"
scope_script="$skills/ssak-review/scripts/review-scope.sh"
scope_head=$(git -C "$preflight_tree" rev-parse HEAD)
scope_base=$(git -C "$preflight_tree" rev-parse feat/stacked-base)
scope() { (cd "$preflight_tree" && bash "$scope_script" "$1" 7 "$scope_head" "$2" "$3" "$scope_head" "$4"); }
check "legacy reviews use full scope" "full missing review record or changed base" "$(scope select main "$scope_base" url1)"
check "records completed review" "recorded" "$(scope record main "$scope_base" url1)"
check "same base permits incremental review" "incremental $scope_head" "$(scope select main "$scope_base" url1)"
check "retarget with unchanged HEAD uses full scope" "full missing review record or changed base" "$(scope select next "$scope_base" url1)"
check "new merge base uses full scope" "full missing review record or changed base" "$(scope select main "$scope_head" url1)"
check "different posted review uses full scope" "full missing review record or changed base" "$(scope select main "$scope_base" url2)"

echo "# prior-review.sh"
prior="$skills/ssak-review/scripts/prior-review.sh"
bash "$prior" abc >/dev/null 2>&1
check "rejects non-number" "2" "$?"
check "asks GitHub for the PR's reviews" "none" "$(stub bash "$prior" 7)"

check "includes earlier pages and selects the last submitted review" "reviewed bbb new
comment open current a:1 u1 | first
comment resolved current b:2 u2 | last" "$(STUB_PRIOR_REVIEWS='reviewed aaa old
reviewed bbb new' STUB_PRIOR_THREADS='comment open current a:1 u1 | first
comment resolved current b:2 u2 | last' stub bash "$prior" 7)"

echo "# review-threads.sh, post-replies.sh"
threads="$skills/ssak-respond/scripts/review-threads.sh"
replies="$skills/ssak-respond/scripts/post-replies.sh"
bash "$threads" abc >/dev/null 2>&1
check "review-threads rejects non-number" "2" "$?"
check "review-threads asks GitHub for the PR's threads" "none" "$(stub bash "$threads" 7)"
on_pr=$(git -C "$repo" rev-parse HEAD)
local_only=$(git -C "$repo" commit-tree -p "$on_pr" -m local "$on_pr^{tree}")
export STUB_POSTS="$tmp/posts.log"
: > "$STUB_POSTS"
echo "Leaving this as is." > "$tmp/r1.md"
echo "Fixed in ${local_only:0:10}: handles the empty list." > "$tmp/r2.md"
echo "Fixed in ${on_pr:0:10}: handles the empty list." > "$tmp/r3.md"
: > "$tmp/empty.md"
# reply [pr line] -- <id>:<file>...: the PR has an open (11), a resolved (12) and an answered (13) thread
reply() {
  local prline="OPEN mine"
  if [ "$1" != -- ]; then prline=$1; shift; fi
  shift
  (cd "$repo" && STUB_GRAPHQL="pr $prline $on_pr
t 11 open
t 12 resolved
t 13 answered" stub bash "$replies" 7 "$@" 2>/dev/null; echo "$?")
}
check "refuses no replies" "2" "$(reply --)"
check "refuses an empty body" "2" "$(reply -- "11:$tmp/empty.md")"
check "refuses a merged PR" "2" "$(reply "MERGED mine" -- "11:$tmp/r1.md")"
check "refuses someone else's PR" "2" "$(reply "OPEN other" -- "11:$tmp/r1.md")"
check "refuses a resolved thread" "2" "$(reply -- "12:$tmp/r1.md")"
check "refuses an id that is not a thread" "2" "$(reply -- "99:$tmp/r1.md")"
check "refuses a commit that is not pushed" "2" "$(reply -- "11:$tmp/r2.md")"
check "one bad reply stops them all" "2" "$(reply -- "11:$tmp/r1.md" "99:$tmp/r1.md")"
check "nothing posted so far" "0" "$(grep -c . "$STUB_POSTS")"
check "replies, and skips a thread I answered last" "replied 11 https://github.com/o/r/pull/7#pullrequestreview-1
skip 13: you already replied last
0" "$(reply -- "11:$tmp/r3.md" "13:$tmp/r1.md")"
check "posted one reply, to that thread" "1" "$(grep -c 'pulls/7/comments/11/replies -X POST -F body=@-' "$STUB_POSTS")"

echo "# pr-status.sh"
prstatus="$skills/ssak-babysit/scripts/pr-status.sh"
check "merge-ready PR in the current repo" "pr OPEN ready mine head abc base main mergeable MERGEABLE merge_state CLEAN review APPROVED https://github.com/other/repo/pull/21
checks pass=2 fail=0 cancel=0 pending=0
threads open=0 answered=0" "$(stub bash "$prstatus" 21)"
check "conflicting PR with CI failures and paginated threads" "pr OPEN draft by them head def base release mergeable CONFLICTING merge_state DIRTY review CHANGES_REQUESTED https://github.com/other/repo/pull/22
checks pass=1 fail=1 cancel=1 pending=1
failing test suite | https://github.com/other/repo/actions/runs/12/job/34
failing cancelled job | -
pending lint (Windows)
threads open=3 answered=3" "$(stub bash "$prstatus" other/repo 22)"
check "closed PR with no checks" "pr CLOSED ready mine head ghi base main mergeable UNKNOWN merge_state UNKNOWN review NONE https://github.com/other/repo/pull/23
checks pass=0 fail=0 cancel=0 pending=0
threads open=0 answered=1" "$(stub bash "$prstatus" 23)"
check "check query failure is not an empty check list" "HTTP 403: checks are unavailable
1" "$(stub bash "$prstatus" 24 2>&1; echo "$?")"
stub bash "$prstatus" --bad/repo 21 >/dev/null 2>&1
check "pr-status rejects unsafe repo" "2" "$?"
stub bash "$prstatus" other/repo --watch >/dev/null 2>&1
check "pr-status rejects non-number" "2" "$?"

echo "# open-pr.sh"
openpr="$skills/ssak-contrib/scripts/open-pr.sh"
git init -q --bare "$tmp/me/repo.git"
git clone -q --bare "$tmp/origin.git" "$tmp/other/repo.git" 2>/dev/null
prrepo="$tmp/pr-repo"
git clone -q "$tmp/origin.git" "$prrepo"
git -C "$prrepo" remote set-url origin https://github.com/other/repo.git
git -C "$prrepo" remote add fork git@github.com:me/repo.git
git -C "$prrepo" branch -q ssak/contrib-5
git -C "$prrepo" branch -q next
echo body > "$tmp/body.md"
STUB_FORK=$(git -C "$tmp/me/repo.git" rev-parse --absolute-git-dir)
STUB_TARGET=$(git -C "$tmp/other/repo.git" rev-parse --absolute-git-dir)
export STUB_FORK STUB_TARGET
op() (
  # Let the guard inspect GitHub URLs. Route the actual push to offline fixtures.
  git() {
    if [ "${3:-}" = push ]; then
      if [ -n "${MOVE_AT_PUSH:-}" ]; then
        command git -C "$2" update-ref refs/heads/feat/race "$MOVE_AT_PUSH" || return 1
      fi
      GIT_ALLOW_PROTOCOL='file' command git \
        -c "url.$STUB_TARGET.insteadOf=https://github.com/other/repo.git" \
        -c "url.$STUB_FORK.insteadOf=git@github.com:me/repo.git" "$@"
    else
      command git "$@"
    fi
  }
  export -f git
  local remote=$1 branch=$2 base=$3; shift 3
  stub bash "$openpr" "$prrepo" "$remote" "$branch" other/repo "$base" "a title" "$tmp/body.md" "${APPROVED_HEAD:-$(git -C "$prrepo" rev-parse --verify "refs/heads/$branch" 2>/dev/null)}" "$@" 2>/dev/null
  echo "$?"
)
check "refuses upstream" "2" "$(op origin ssak/contrib-5 main)"
check "refuses a same-name repo that is not a fork" "2" "$(STUB_PARENT=other/another op fork ssak/contrib-5 main)"
check "refuses the contrib branch when it is the default" "2" "$(STUB_DEFAULT_BRANCH=ssak/contrib-5 op fork ssak/contrib-5 main)"
check "pushes to the fork, opens a draft" "https://github.com/other/repo/pull/9
0" "$(op fork ssak/contrib-5 main)"
check "draft with fork head" "1" "$(grep -c -- '--draft --base main --head me:ssak/contrib-5' "$STUB_LOG")"
check "branch on the fork" "$(git -C "$prrepo" rev-parse ssak/contrib-5)" "$(git -C "$tmp/me/repo.git" rev-parse ssak/contrib-5)"
git -C "$prrepo" branch -q feat/x
git -C "$prrepo" branch -q fix/x
git -C "$prrepo" branch -q ssak/issue-2
git -C "$prrepo" remote add spoof https://not-github.invalid/other/repo.git
git -C "$prrepo" remote add override https://github.com/other/repo.git
git -C "$prrepo" remote set-url --push override git@github.com:me/repo.git
git -C "$prrepo" remote add multiple https://github.com/other/repo.git
git -C "$prrepo" remote set-url --add --push multiple https://github.com/other/repo.git
git -C "$prrepo" remote set-url --add --push multiple git@github.com:me/repo.git
check "refuses another repo's remote" "2" "$(op fork feat/x main)"
check "refuses the repo path on another host" "2" "$(op spoof feat/x main)"
check "refuses a push URL that differs from the target repo" "2" "$(op override feat/x main)"
check "refuses multiple push URLs" "2" "$(op multiple feat/x main)"
check "refuses the default branch with a different base" "2" "$(op origin main next)"
check "refuses a non-default base branch" "2" "$(op origin next next)"
check "refuses a missing head branch" "2" "$(op origin feat/none main)"
check "feat branch: pushes to origin, opens a draft" "https://github.com/other/repo/pull/9
0" "$(op origin feat/x main --new-only)"
check "draft with same-repo head" "1" "$(grep -c -- '--draft --base main --head feat/x ' "$STUB_LOG")"
check "feat branch on the repo" "$(git -C "$prrepo" rev-parse feat/x)" "$(git -C "$tmp/other/repo.git" rev-parse feat/x)"
check "fix branch: opens a draft against the parent branch" "https://github.com/other/repo/pull/9
0" "$(op origin fix/x feat/x --new-only)"
check "stacked draft uses its immediate parent" "1" "$(grep -c -- '--draft --base feat/x --head fix/x ' "$STUB_LOG")"
check "issue branch: pushes to origin, opens a draft" "https://github.com/other/repo/pull/9
0" "$(op origin ssak/issue-2 main)"
check "contrib name in new-only mode: opens a same-repo draft" "https://github.com/other/repo/pull/9
0" "$(op origin ssak/contrib-5 main --new-only)"
check "new-only mode uses the same-repo head" "1" "$(grep -c -- '--head ssak/contrib-5 ' "$STUB_LOG")"
old_head=$(git -C "$prrepo" rev-parse feat/x)
git -C "$prrepo" commit -q --allow-empty -m more && git -C "$prrepo" branch -q -f feat/x HEAD
: > "$STUB_LOG"
check "changed head after approval refuses push" "2" "$(APPROVED_HEAD="$old_head" op origin feat/x main)"
check "refused head leaves remote unchanged" "$old_head" "$(git -C "$tmp/other/repo.git" rev-parse feat/x)"
git -C "$prrepo" branch feat/race "$old_head"
check "move during push still opens approved draft" "https://github.com/other/repo/pull/9
0" "$(MOVE_AT_PUSH="$(git -C "$prrepo" rev-parse HEAD)" op origin feat/race main)"
check "race pushed exactly the approved commit" "$old_head" "$(git -C "$tmp/other/repo.git" rev-parse feat/race)"
: > "$STUB_LOG"
check "new-only mode refuses an existing PR" "2" "$(STUB_OPEN_PR='https://github.com/other/repo/pull/8 me' op origin feat/x main --new-only)"
check "new-only mode leaves the existing PR's head alone" "$old_head" "$(git -C "$tmp/other/repo.git" rev-parse feat/x)"
check "rerun: pushes to my open PR, opens none" "https://github.com/other/repo/pull/8
0" "$(STUB_OPEN_PR='https://github.com/other/repo/pull/8 me' op origin feat/x main)"
check "rerun: no second PR" "" "$(cat "$STUB_LOG")"
check "rerun: new commit on the repo" "$(git -C "$prrepo" rev-parse feat/x)" "$(git -C "$tmp/other/repo.git" rev-parse feat/x)"
check "refuses someone else's open PR from the branch" "2" "$(STUB_OPEN_PR='https://github.com/other/repo/pull/8 them' op origin feat/x main)"

echo "# check-conventions.sh"
conventions="$skills/ssak-pr/scripts/check-conventions.sh"
rules_base=$(git -C "$prrepo" rev-parse HEAD)
rules_bad=$(git -C "$prrepo" commit-tree "$rules_base^{tree}" -p "$rules_base" -m 'wrong type' -m 'Deprecated-Key: unwanted')
rules_head=$(git -C "$prrepo" commit-tree "$rules_base^{tree}" -p "$rules_bad" -m 'fix: valid subject' -m 'Signed-off-by: Test <t@t>')
git -C "$prrepo" branch feat/conventions "$rules_head"
rules() { bash "$conventions" "$prrepo" feat/conventions "$1" "$rules_head" "${@:2}"; }
out=$(rules "$rules_base" --branch-ere '^topic/' --subject-ere '^fix: ' --require-trailer Signed-off-by --forbid-trailer Deprecated-Key)
check "convention mismatches block approval" 1 "$?"
check "checks the branch and every outgoing commit" "branch feat/conventions fails --branch-ere ^topic/
commit $rules_bad fails --subject-ere ^fix: : wrong type
commit $rules_bad fails --require-trailer Signed-off-by: missing
commit $rules_bad fails --forbid-trailer Deprecated-Key: Deprecated-Key: unwanted" "$out"
check "stacked range excludes parent commits" "checked feat/conventions $rules_head commits=1" "$(rules "$rules_bad" --subject-ere '^fix: ' --require-trailer Signed-off-by)"
check "undeclared rules do not block" "checked feat/conventions $rules_head commits=2" "$(rules "$rules_base")"
rules "$rules_base" --branch-ere '[' >/dev/null 2>&1
check "invalid project pattern reported" 2 "$?"
check "custom contribution branch can push to the verified fork" "https://github.com/other/repo/pull/9
0" "$(op fork feat/conventions main --contrib)"
check "custom contribution branch cannot push to upstream" "2" "$(op origin feat/conventions main --contrib)"

echo "# setup-fork.sh"
setupfork="$skills/ssak-contrib/scripts/setup-fork.sh"
git remote add fork "$tmp/me/repo.git"
git remote add upstream "$tmp/other/repo.git"
bash "$setupfork" bad 1 >/dev/null 2>&1
check "setup-fork rejects bad repo" "2" "$?"
bash "$setupfork" other/repo abc >/dev/null 2>&1
check "setup-fork rejects bad issue" "2" "$?"
check "setup-fork reuses clone and creates branch" "fork me/repo
push-remote fork
base upstream/main
path $root
branch ssak/contrib-8" "$(stub bash "$setupfork" other/repo 8 main)"
check "setup accepts the project head convention" "branch fix/upstream-8" "$(stub bash "$setupfork" other/repo 8 main fix/upstream-8 | tail -1)"
stub bash "$setupfork" other/repo 8 main main >/dev/null 2>&1
check "setup refuses protected contribution head" 2 "$?"
echo dirty > "$repo/dirty"
stub bash "$setupfork" other/repo 8 main >/dev/null 2>&1
check "setup-fork exits 3 on dirty clone" "3" "$?"
rm -f "$repo/dirty" && git switch -q main

echo "# guidelines.sh, find-issues.sh, issue-status.sh"
guidelines="$skills/ssak-contrib/scripts/guidelines.sh"
findissues="$skills/ssak-issue/scripts/find-issues.sh"
issuestatus="$skills/ssak-contrib/scripts/issue-status.sh"
bash "$guidelines" bad >/dev/null 2>&1
check "guidelines rejects bad repo" "2" "$?"
check "guidelines extracts rules and changeset note" "===== note =====
.changeset/ directory exists: changesets are likely required.

===== CONTRIBUTING.md =====
rule text" "$(STUB_CONTENTS="$(printf 'dir .changeset .changeset\nfile CONTRIBUTING.md CONTRIBUTING.md\nfile README.md README.md')" stub bash "$guidelines" other/repo)"
bash "$findissues" bad >/dev/null 2>&1
check "find-issues rejects bad repo" "2" "$?"
bash "$findissues" other/repo --bad >/dev/null 2>&1
check "find-issues rejects bad flag" "2" "$?"
check "find-issues beginner with no labels" "no beginner labels (good first issue, help wanted, ...) in other/repo" \
  "$(STUB_LABELS='' stub bash "$findissues" other/repo --beginner)"
bash "$issuestatus" bad 1 >/dev/null 2>&1
check "issue-status rejects bad repo" "2" "$?"
bash "$issuestatus" other/repo 0 >/dev/null 2>&1
check "issue-status rejects bad issue" "2" "$?"

echo "# find-issues.sh, issue-status.sh grouping (gh jq)"
if gh auth status >/dev/null 2>&1; then
  # A gh that answers from fixtures but runs each --jq program through the real gh's own jq
  realgh=$(command -v gh)
  mkdir "$tmp/bin3" && cat > "$tmp/bin3/gh" <<EOF
#!/bin/sh
case "\$1 \$2" in
  "api user") echo me; exit 0 ;;
  "label list") printf '%s\n' "\$STUB_LABELS"; exit 0 ;;
  "api graphql") fixture=\$(cat "\$STUB_FIXTURE") ;;
  "pr view") fixture='{"state": "MERGED", "author": {"login": "them"}}' ;;
  *) exit 1 ;;
esac
prog=
while [ \$# -gt 0 ]; do case \$1 in -q | --jq) prog=\$2; shift ;; esac; shift; done
exec "$realgh" api rate_limit --jq "\$fixture | (\$prog)"
EOF
  chmod +x "$tmp/bin3/gh"
  jqstub() { PATH="$tmp/bin3:$PATH" "$@"; }
  # pr <number> <state> <author> <repo>, issue <number> <title> <assignees> <labels> <closing PRs> <timeline> <comments>
  pr() { printf '{"number": %s, "url": "u/%s", "state": "%s", "author": {"login": "%s"}, "repository": {"nameWithOwner": "%s"}}' "$1" "$1" "$2" "$3" "$4"; }
  logins() { local o='' l; for l in "$@"; do o="$o${o:+, }{\"login\": \"$l\"}"; done; echo "$o"; }
  issue() {
    printf '{"number": %s, "title": "%s", "url": "u/i%s", "state": "OPEN", "stateReason": null, "updatedAt": "2026-01-0%sT00:00:00Z",' "$1" "$2" "$1" "$1"
    printf ' "assignees": {"nodes": [%s]}, "labels": {"nodes": [%s]},' "$3" "$4"
    printf ' "closedByPullRequestsReferences": {"nodes": [%s]}, "timelineItems": {"nodes": [%s]}, "comments": {"totalCount": %s, "nodes": [%s]}}' "$5" "$6" "$7" "${8:-}"
  }
  comment() { printf '{"createdAt": "2026-01-02T00:00:00Z", "author": {"login": "%s"}, "body": "%s"}' "$1" "$2"; }
  { printf '{"data": {"search": {"issueCount": 42, "nodes": ['
    issue 1 "Plain bug" "" "" "" "" 0; printf ,
    issue 2 "Mine" "$(logins me)" "" "" "" 0; printf ,
    issue 3 "Claimed" "" "" "" "" 1 "$(comment them "I will take this one")"; printf ,
    issue 4 "Triage" "" '{"name": "needs triage"}' "" "" 0; printf ,
    issue 5 "Closing PR" "" "" "$(pr 50 OPEN them other/repo)" "" 0; printf ,
    issue 6 "Assigned" "$(logins them)" "" "" "" 0; printf ,
    issue 7 "Closed PR" "" "" "$(pr 70 CLOSED them other/repo)" "" 0; printf ,
    issue 8 "Mentioned elsewhere" "" "" "" "{\"__typename\": \"CrossReferencedEvent\", \"source\": $(pr 80 OPEN them fork/repo)}" 0; printf ,
    issue 9 "Mentioned here" "" "" "" "{\"__typename\": \"CrossReferencedEvent\", \"source\": $(pr 90 OPEN them other/repo)}" 0
    printf ']}}}'; } > "$tmp/search.json"
  check "find-issues groups issues" "query: repo:other/repo is:issue is:open sort:updated-desc
matched 42, showing 9
FREE:
  #2 Mine · updated 2026-01-02 · 0 comments · assigned to you
  #1 Plain bug · updated 2026-01-01 · 0 comments
  #7 Closed PR · updated 2026-01-07 · 0 comments
  #8 Mentioned elsewhere · updated 2026-01-08 · 0 comments
CLAIMED (read the claim before taking):
  #3 Claimed · updated 2026-01-03 · 1 comments
    claim: 2026-01-02 them: I will take this one
NOT READY (labels say wait):
  #4 Triage [needs triage] · updated 2026-01-04 · 0 comments
    needs triage
TAKEN (skip):
  #5 Closing PR · updated 2026-01-05 · 0 comments
    PR other/repo#50 OPEN by them [closes]
  #6 Assigned · updated 2026-01-06 · 0 comments
    assigned: them
  #9 Mentioned here · updated 2026-01-09 · 0 comments
    PR other/repo#90 OPEN by them [mentions]" "$(STUB_FIXTURE="$tmp/search.json" jqstub bash "$findissues" other/repo)"
  check "find-issues beginner query" "query: repo:other/repo is:issue is:open sort:updated-desc no:assignee label:\"good first issue\",\"help wanted\"" \
    "$(STUB_LABELS="$(printf 'bug\ngood first issue\nhelp wanted')" STUB_FIXTURE="$tmp/search.json" jqstub bash "$findissues" other/repo --beginner | head -1)"
  { printf '{"data": {"repository": {"issue": '
    issue 3 "Claimed" "$(logins them)" '{"name": "bug"}' "$(pr 50 CLOSED them other/repo)" "{\"__typename\": \"ConnectedEvent\", \"subject\": $(pr 51 OPEN them other/repo)}" 2 \
      "$(comment them "I will take this one"), $(comment rev "Maybe see https://github.com/up/lib/pull/12 and #13, not #3")"
    printf '}}}'; } > "$tmp/issue.json"
  check "issue-status reports what decides the issue" "me: me
issue: Claimed
url: u/i3
state: OPEN 
assignees: them
labels: bug
linked PRs (closes = closing keyword, linked/unlinked = Development sidebar, mentions = PR references the issue):
  other/repo#50 CLOSED by them [closes]
  other/repo#51 OPEN by them [linked]
claim comments:
  2026-01-02 them: I will take this one
last comments (2 of 2):
  2026-01-02 them: I will take this one
  2026-01-02 rev: Maybe see https://github.com/up/lib/pull/12 and #13, not #3
PRs linked in comments:
  other/repo#13 MERGED by them
  up/lib#12 MERGED by them" "$(STUB_FIXTURE="$tmp/issue.json" jqstub bash "$issuestatus" other/repo 3)"
else
  echo "skip (gh not logged in)"
fi

echo "# claim regex, prior review, review threads (gh jq)"
if gh auth status >/dev/null 2>&1; then
  # shellcheck source=skills/ssak-issue/scripts/common.sh
  . "$skills/ssak-issue/scripts/common.sh"
  cases='["I will take this", "Can I work on this issue?", "I am working on it now", "/assign",
    "please assign this to me", "Thanks for the fix!", "Can it be fixed in 2.0?", "/takeover"]'
  check "claims" "true,true,true,true,true,false,false,false" \
    "$(gh api rate_limit --jq "$JQ_DEFS $cases | map(test(claim_re; \"i\") | tostring) | join(\",\")")"
  # shellcheck source=skills/ssak-review/scripts/common.sh
  . "$skills/ssak-review/scripts/common.sh"
  data='{"data": {"viewer": {"login": "me"}, "repository": {"pullRequest": {
    "reviews": {"nodes": [{"state": "COMMENTED", "url": "u/old", "commit": {"oid": "aaa"}, "author": {"login": "me"}},
      {"state": "APPROVED", "url": "u/other", "commit": {"oid": "ccc"}, "author": {"login": "them"}},
      {"state": "COMMENTED", "url": "u/new", "commit": {"oid": "bbb"}, "author": {"login": "me"}},
      {"state": "PENDING", "url": "u/draft", "commit": {"oid": "ddd"}, "author": {"login": "me"}}]},
    "reviewThreads": {"nodes": [
      {"isResolved": false, "isOutdated": false, "path": "a.ts", "line": 12, "originalLine": 10,
       "comments": {"nodes": [{"url": "u/c1", "body": "**[High] x**\n\nbreaks", "author": {"login": "me"}}]}},
      {"isResolved": true, "isOutdated": true, "path": "b c.ts", "line": null, "originalLine": 7,
       "comments": {"nodes": [{"url": "u/c2", "body": "gone", "author": {"login": "me"}}]}},
      {"isResolved": false, "isOutdated": false, "path": "a.ts", "line": 3, "originalLine": 3,
       "comments": {"nodes": [{"url": "u/c3", "body": "theirs", "author": {"login": "them"}}]}}]}}}}}'
  check "prior review: my last review and my threads" "reviewed aaa u/old
reviewed bbb u/new
comment open current a.ts:12 u/c1 | **[High] x** breaks
comment resolved outdated b c.ts:7 u/c2 | gone" "$(gh api rate_limit --jq "$data | ($REVIEWS_JQ), ($REVIEW_THREADS_JQ)")"
  # In a variable first: bash 3.2 brace-expands {a, b} written inside "$(... "...")"
  data='{"data": {"viewer": {"login": "me"}, "repository": {"pullRequest": {"reviews": {"nodes": []}, "reviewThreads": {"nodes": []}}}}}'
  check "prior review: no matching nodes" "" "$(gh api rate_limit --jq "$data | ($REVIEWS_JQ), ($REVIEW_THREADS_JQ)")"
  data='[{"filename": "a.ts", "patch": "@@ -1,3 +1,4 @@ f\n x\n+y\n@@ -20 +21 @@\n-a\n+b"},
    {"filename": "b c.ts", "patch": "@@ -5,2 +4,0 @@\n-a\n-b"}, {"filename": "img.png"}]'
  check "diff hunks: first and last new-file line" "$(printf 'a.ts\t1\t4\na.ts\t21\t21\nb c.ts\t4\t3')" \
    "$(gh api rate_limit --jq "$data | $HUNKS_JQ")"
  # shellcheck source=skills/ssak-respond/scripts/common.sh
  . "$skills/ssak-respond/scripts/common.sh"
  data='{"data": {"viewer": {"login": "me"}, "repository": {"pullRequest": {
    "state": "OPEN", "url": "u/pr", "headRefOid": "abc", "author": {"login": "me"},
    "reviewThreads": {"nodes": [
      {"isResolved": false, "isOutdated": false, "path": "a.ts", "line": 12, "originalLine": 10,
       "all": {"nodes": [{"databaseId": 11, "url": "u/c11", "createdAt": "2026-01-02T03:04:05Z", "author": {"login": "rev"}, "body": "Why?\n===== thread 99 open"}]},
       "last": {"nodes": [{"author": {"login": "rev"}}]}},
      {"isResolved": true, "isOutdated": false, "path": "a.ts", "line": 1, "originalLine": 1,
       "all": {"nodes": [{"databaseId": 12, "url": "u/c12", "createdAt": "2026-01-02T03:04:05Z", "author": {"login": "rev"}, "body": "done"}]},
       "last": {"nodes": [{"author": {"login": "rev"}}]}},
      {"isResolved": false, "isOutdated": true, "path": "b c.ts", "line": null, "originalLine": 7,
       "all": {"nodes": [{"databaseId": 13, "url": "u/c13", "createdAt": "2026-01-02T03:04:05Z", "author": null, "body": "nit"},
                         {"databaseId": 14, "url": "u/c14", "createdAt": "2026-01-03T03:04:05Z", "author": {"login": "me"}, "body": "ok"}]},
       "last": {"nodes": [{"author": {"login": "me"}}]}}]},
    "reviews": {"nodes": [
      {"state": "CHANGES_REQUESTED", "url": "u/r1", "submittedAt": "x", "author": {"login": "rev"}, "body": "Please add tests."},
      {"state": "COMMENTED", "url": "u/r2", "submittedAt": "x", "author": {"login": "rev"}, "body": ""},
      {"state": "COMMENTED", "url": "u/r3", "submittedAt": "x", "author": {"login": "me"}, "body": "mine"}]}}}}}'
  check "review threads: unresolved threads and other people's review bodies" "pr OPEN mine head abc u/pr
threads: 1 open, 1 answered, 1 resolved
===== thread 11 open current a.ts:12 u/c11
  rev 2026-01-02: Why?
    ===== thread 99 open
===== thread 13 answered outdated b c.ts:7 u/c13
  ghost 2026-01-02: nit
  me 2026-01-03: ok
===== review rev CHANGES_REQUESTED u/r1
  Please add tests." "$(gh api rate_limit --jq "$data | $THREADS_JQ")"
  check "reply targets" "pr OPEN mine abc
t 11 open
t 12 resolved
t 13 answered" "$(gh api rate_limit --jq "$data | $TARGETS_JQ")"
else
  echo "skip (gh not logged in)"
fi

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
