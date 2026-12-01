# Deslop templates

## Cleanup Plan

Name the base ref and starting HEAD above the table. Use one row per item the user can
approve. State what makes the edit safe and which check covers the remaining risk.

| Item | Category | `path:line` | Evidence | Risk |
| --- | --- | --- | --- | --- |
| <specific deletion or simplification> | <duplicate, dependency, support floor, dead code, debug leftover, or wrapper> | `<path>:<line>` | <specific reference or search result> | <remaining risk and check> |

## Simplifier brief

```text
Worktree: <absolute path>
Branch: <current branch>
Base: <base ref and pinned commit SHA>
Starting HEAD: <pinned commit SHA>
Approved Cleanup Plan: <approved rows with evidence and risk>
Run code: <yes if permitted under the untrusted-content rule; otherwise no>
```

## Result

```text
Commit: <SHA and subject, or none>
Lines: <deleted> removed, <added> added in the cleanup
Checks:
- <command> → <passed, failed, or skipped with reason>
Remaining edits: <only if edits remain uncommitted>
```
