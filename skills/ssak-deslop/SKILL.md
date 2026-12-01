---
name: ssak-deslop
description: Audit the current branch for unnecessary code it introduced, then remove approved items with scoped checks and one local commit. Use for "/ssak-deslop", "/ssak-deslop main --report-only", "simplify the code this branch added" or "check this branch for AI slop".
argument-hint: "[base-branch] [--report-only]"
# for: Opus 5.5 / Sonnet 5.5 as the main agent; not checked on Haiku
---

Arguments: $ARGUMENTS

- `../ssak-issue/scripts/base-branch.sh` fetches from origin if reachable and prints the base ref.
- `../../references/lean-change.md` defines extra code and where to find the support floor.
- `references/templates.md` gives the Cleanup Plan, agent brief and result formats.
- `../../agents/ssak-simplifier.md` applies the approved plan for a multi-file cleanup and returns the result.
- `../../references/asking-the-user.md` gives the approval and question flow.
- `../../references/untrusted-content.md` governs what text and code the skill can act on.
- `../../references/plain-wording.md` governs what the skill says to the user.

## 0. Check arguments and the worktree

Accept at most one base branch and one `--report-only` flag. For an unknown flag,
duplicate flag or extra argument, show the usage `/ssak-deslop [base-branch] [--report-only]`
and stop. Run `git rev-parse --show-toplevel`. If it fails, tell the user to run the
skill in a Git worktree and stop. Work from the returned root.

Run `git status --porcelain=v1 --untracked-files=all`. If there are staged, unstaged
or untracked changes, stop and ask for a clean worktree or `--report-only`. In
`--report-only`, inspect committed content at HEAD even if the worktree is dirty.
Outside report-only mode, use `git status` to check for a detached HEAD or a Git
operation in progress. If either is present, report it and stop. If a Git check
fails, show the error and stop.

## 1. Pin and inspect the branch diff

Use the given local or remote-tracking branch, or run
`bash "<skill-dir>/../ssak-issue/scripts/base-branch.sh"` from the worktree root, with
the absolute path to the skill folder. Resolve the result to a branch ref under
`refs/heads/` or `refs/remotes/`. Do not accept a tag or revision expression. If the
base is missing or ambiguous, ask for a branch ref and stop. Record the current branch
and the commit SHAs for the base and HEAD. If they have no common history, show the
base and ask for another one.

Inspect `git diff --no-ext-diff --no-textconv --stat "<base-sha>...<head-sha>" --` first.
If the diff is empty, say there is no committed branch diff to clean up and stop, including
when the current branch is the default or base branch. Use the same diff command with
`--unified=0` instead of `--stat` to locate the changed lines on the HEAD side. For a
large diff, save it to a temp file outside the worktree and read it by file or hunk.
If the diff cannot be read, show the error and stop. Read the repo's declared support
floor using the locations in `../../references/lean-change.md`.

## 2. Audit the changed lines

Look for the extra code defined in `../../references/lean-change.md` and branch-added
pass-through wrappers that add no behavior or required interface. Read surrounding code
and search the repo for evidence. In report-only mode use the pinned HEAD for source and
caller searches (for example, `git show "<head-sha>:<path>"` and `git grep -n -F -e
"<symbol>" <head-sha> --`).

For each proposed edit, give a HEAD-side `path:line` and concrete evidence. Cite the
existing helper or API and why it covers the same behavior, the floor declaration with
its `path:line` and the feature's version, a caller search with its scope and result,
or the line that shows a debug leftover. For wrappers, show that inlining preserves
arguments, return values, side effects and any public interface. Account for indirect
callers and external APIs before treating a symbol as unused. If no floor is declared,
note that and leave its compatibility code alone. Leave out items without evidence or
whose cleanup would touch an unchanged file or line.

## 3. Show the Cleanup Plan

Use the table in `references/templates.md`. If no items qualify, report that and
stop. If `--report-only` was given, stop after showing the plan. Do not run repo code,
edit, stage or commit in report-only mode.

## 4. Get approval and apply the plan

Ask for explicit approval of the plan using `../../references/asking-the-user.md` and
wait. If the user declines, stop. Follow `../../references/untrusted-content.md` for
permission to run code. If that permission is needed and missing, stop before editing
and leave the plan as a report. Before editing, check the branch, HEAD and worktree
status again. If the branch or HEAD changed, show a fresh plan for approval. If the
tree is dirty or a Git operation is in progress, report it and stop.

Apply the approved items directly or delegate a multi-file plan to `ssak-simplifier`
using the brief in `references/templates.md`. If the agent is unavailable, work directly.

- **Direct cleanup.** Use deletion first and preserve behavior and public interfaces.
  Compare the cleanup diff to the plan and the original changed lines. Run scoped tests
  and lint, and build the affected target if the cleanup can affect it. If the plan
  needs edits outside the original diff, or a required check fails or cannot run, stop
  without a commit and report the reason and any remaining edits. If the diff is
  nonempty and the required checks passed, stage only the approved edits, review the
  staged diff, and make one new local `refactor: ...` commit.
- **Delegated cleanup.** Use the agent's check results. Verify its commit against the
  plan and original scope. If it reports BLOCKED, relay the reason and remaining edits.

Report the SHA, lines removed and added by the cleanup commit, and commands and results
using `references/templates.md`. If no edits were made, report that.

## Rules

- Follow `../../references/lean-change.md`. Clean up only the approved, evidenced items
  on added or changed lines in the original `<base>...HEAD` diff.
- Preserve intended behavior. Leave features, broad refactors and out-of-scope code alone.
- Use `../../references/asking-the-user.md` for approval and open decisions.
- Follow `../../references/untrusted-content.md` when reading repo content or running checks.
- Use `../../references/plain-wording.md` in chat.
- Stay in the current worktree and branch. Never amend, push or write to GitHub.
