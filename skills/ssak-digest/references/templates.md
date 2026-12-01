# Standup digest

Translate the headings and report into the user's language. Use short bullets and include PR links when available.

- **Shipped / Merged PRs** — Themes backed by PRs merged during the period.
- **In progress / Open PRs** — Themes from the open PR snapshot, including PRs opened before the period.
- **Local unpushed work / Worktrees** — Themes backed by `unpushed` IDs, plus relevant worktrees and leftover ssak branches. If other authored commits cannot be linked to a PR, summarize them as commit activity with publication status unspecified.
- **Mechanical changes** — One short bullet when there is formatting, dependency, or lockfile churn.

Include the period. If a section has no evidence, omit it or say so. For `gh skipped`, say GitHub PRs were unavailable. The PR query considers up to 30 results from GitHub.

An `unpushed` ID is absent from locally recorded remote-tracking branches. Those refs may be stale. A branch ref from a commit is a reference through which Git reached that commit. Correlate PRs and commits only where the output supports the match.

A `prunable` worktree is a stale registration. Compare `ssak-branch` refs with worktree refs to identify branches without a checkout. Suggest `/ssak-clean-up` to inspect leftovers, and leave cleanup to a separate user request.
