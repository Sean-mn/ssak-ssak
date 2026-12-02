# ssak-review chat report template

The report shown to the user in chat. The verdict and counts come last, so the user sees them without scrolling up. Replace `<...>` with real values. Omit a severity section when it has no findings, and "Earlier review" when this is the first review. What gets posted to GitHub with `--comment` is in `inline-template.md`.

## Severity
- 🔴 **Critical**: will break production or lose or expose data if merged. Must fix before merge.
- 🟠 **High**: likely bug, security weakness, or breaking change under realistic conditions. Should fix before merge.
- 🟡 **Medium**: edge case bug, missing error handling, missing test for changed behavior, lint error, team rule violation, or extra code the PR does not need (duplicate, unneeded dependency, compatibility code below the support floor, dead code). Fix in this PR if cheap.
- ⚪ **Low**: minor issue or suggestion with a concrete benefit. Optional.

## Chat report
```
## PR #<num> review: <title>
<url> · effort: <level> · base: <base> · head: <short sha>

### 🔴 Critical
1. **<short title>** — `<path>:<line>`
   - Problem: <what is wrong>
   - Impact: <what happens in production, under which input or condition>
   - Fix: <concrete change>

### 🟠 High
...

### 🟡 Medium
...

### ⚪ Low
...

### Earlier review
<When the earlier review SHA and URL are available: Last reviewed at <short sha>: <review url>. The findings above are new since then.>
- ✅ fixed: `<path>:<line>` <short title> (<comment url>)
- ⏳ still open: `<path>:<line>` <short title> (<comment url>)<", thread resolved" when its thread is resolved>

### Checks
- Reviewed: <full PR or incremental from <short sha>, with reason for full fallback when applicable>. <n>/<total> changed files in scope<; not read: `<path>` (<generated / lockfile / vendored / binary>)>
- Lint: <command> → <pass / n errors on changed lines, or "skipped: <reason>">
- Build / type check: <command> → <result, "not run at this effort", or "skipped: <reason>">
- Tests: <command> → <result, "not run at this effort", or "skipped: <reason>">
- Team rules checked: <files read, or "none found">
- Pre-existing: <lint errors on lines the PR did not change, or "none">
<Security or refutation limits, when a requested pass did not finish.>

### Worktree
<removed, or kept: reason. Remove it later with /ssak-clean-up review-<num>>

### Summary
**Verdict**: <one line: e.g. "2 issues must be fixed before merge" / "No blocking issues">

| Severity | Count |
|---|---|
| 🔴 Critical | <n> |
| 🟠 High | <n> |
| 🟡 Medium | <n> |
| ⚪ Low | <n> |

<With --comment, filled in by the main agent after posting: "Posted: <review URLs>" or "Posted: nothing". Omit without --comment.>
```

## Reviewer brief (ssak-reviewer, two or more PRs)
```
Review PR #<num> at effort <level>.
- worktree: <worktree path> at head <head sha>  (already checked out; do all reads and commands inside it)
- skill dir: <ssak-review skill dir>
- fork PR: <no / yes, by <author>>
- run code: <yes / no (read only: no install, lint, build or tests; use gh pr checks <num>)>
- report language: <the user's language>
- inline comments: <yes / no>
- full review (--full): <yes / no>
- security requested (--security): <yes / no>
Return the captured base branch, base OID and head OID in your defined report format.
```

## Multi-PR report
Shown last when two or more PRs were reviewed, after each PR's "Chat report" in PR number order. Leave out the Posted column without `--comment`.
```
## ssak-review: <n> PRs · effort: <level>

| PR | Model | Verdict | 🔴 | 🟠 | 🟡 | ⚪ | Posted |
|---|---|---|---|---|---|---|---|
| #<num> <title> | <reviewer model, e.g. opus> | <one line> | <n> | <n> | <n> | <n> | <review URLs / nothing to post> |

<Not reviewed: #<num>: <reason>. Omit when every PR was reviewed.>
```
