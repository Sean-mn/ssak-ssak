English | [한국어](README.ko.md)

# ssak-ssak

Personal skill harness for Claude Code, Codex and Antigravity: issue work, draft PRs, PR review, review replies, open source contributions and cleanup.

[![version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FSean-mn%2Fssak-ssak%2Fmain%2F.claude-plugin%2Fplugin.json&query=%24.version&label=version&color=blue)](.claude-plugin/plugin.json)
[![Claude Code](https://img.shields.io/badge/Claude_Code-plugin-D97757)](#claude-code)
[![Codex](https://img.shields.io/badge/Codex-plugin-412991)](#codex)
[![Antigravity](https://img.shields.io/badge/Antigravity-plugin-4285F4)](#antigravity)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

## Quick Start

Requires `git`, `bash` (Git Bash on Windows) and the [GitHub CLI](https://cli.github.com/) signed in with `gh auth login`.

Codex and Antigravity can reuse a project's existing `.claude/rules`. [Setup and supported paths](docs/project-rules.md).

### Claude Code

```
/plugin marketplace add Sean-mn/ssak-ssak
/plugin install ssak-ssak@ssak-ssak
```

Update with `/plugin marketplace update ssak-ssak`, then update the plugin from `/plugin` and restart.

### Codex

```bash
codex plugin marketplace add Sean-mn/ssak-ssak
codex plugin add ssak-ssak@ssak-ssak
```

Update with `codex plugin marketplace upgrade`.

### Antigravity

```bash
git clone https://github.com/Sean-mn/ssak-ssak.git
agy plugin install ./ssak-ssak
```

Update with `git pull`, then `agy plugin install ./ssak-ssak` again.

## Skills

| Command | What it does |
|---|---|
| `/ssak-clarify <issue# \| idea> [--issue]` | Turns a vague idea or GitHub issue into a testable spec before implementation. Reads the repo, asks focused questions, and shows a GitHub issue draft in chat with `--issue`. |
| `/ssak-issue <issue#> [issue#...]` | Works on GitHub issues, each checked by a verifier agent. Two or more run in parallel worktrees; a scout agent first maps the files each issue touches so overlapping issues go to one worker. Issues that depend on each other (GitHub "blocked by" links or "depends on #N") run in order on stacked branches; an open dependency outside the run is asked about first. You see the outcomes per issue and across the stack. Clear local work proceeds immediately. The agent asks if the outcome, scope or permissions need a decision. An existing test can verify a fix when it catches the regression. The report shows which outcomes passed, failed or remain unverified. Independent worktrees are cleaned up after verification and rework, prerequisite worktrees after their verified commits reach each dependent, and final worktrees after shared checks and rework. Branches are kept. Workers read known source ranges directly and retrieve search matches or test failures from saved output. Worktree checkpoints carry decisions and unfinished work into the next session. Rework starts in a fresh session in the same worktree when a worker has used at least 75% of its context window or its usage is unknown. |
| `/ssak-issue <issue#>... --pr` | Same, then shows a PR draft for each issue that passed verification and opens them as draft PRs after you approve. Checks the branch name and each outgoing commit against declared project rules before draft approval. |
| `/ssak-pr [--base <branch>] [--stack <branch>...]` | Shows a draft PR for the current branch or for each listed branch in a bottom-up stack. Lists reused checks and opens the drafts after you approve. Checks the branch name and each outgoing commit against declared project rules before draft approval. |
| `/ssak-issue --find` | Lists open issues nobody has taken yet. |
| `/ssak-issue <issue#> <issue#>... --headless [model] [effort]` | Same, but each worker runs as a background `claude -p` session, with no pane. Workers get the calling session's permission mode and allow rules; a command they are not allowed to run ends that issue as BLOCKED. Needs the Claude Code CLI. |
| `/ssak-review [low\|medium\|high\|xhigh] <pr#> [pr#...] [--comment] [--summary] [--full] [--security]` | Reviews PRs for production impact, lint, team rules and code the PR does not need (duplicate helpers, unneeded dependencies, polyfills below the repo's declared support floor). With no effort given, reviews at high. It checks changed hunks against linked issues and flags changed behavior that lacks tests. Two or more are reviewed in parallel, one reviewer agent per PR. `--comment` posts each finding as its own inline comment. Re-reviews verify earlier comments at HEAD and check the changes since the last review plus their directly affected callers or consumers. Only new findings are posted. Use `--full` to recheck the whole PR. The skill also uses the whole diff if the target or merge base changed, or the previous scope is unavailable. `--security` adds the read-only `ssak-security-reviewer` at any effort. At `xhigh`, the agent also runs automatically for PRs that touch high-risk surfaces such as auth, secrets or CI. For a PR from someone else's fork it asks before running that PR's code (install, lint, build, tests) and otherwise reviews by reading alone. |
| `/ssak-impact [<path-or-symbol> \| --diff [base-branch]] [--run-checks]` | Maps what a refactor or branch diff could break outside the change. Reports Certain, Likely and Unlikely dependents with file and line evidence. With no targets, compares the local base branch to HEAD. `--run-checks` runs targeted read-only checks for Certain and Likely dependents. |
| `/ssak-ci-doctor [owner/repo] [pr#]` | Finds the first real CI error, checks whether the PR caused it, and suggests a fix. Groups matrix jobs that share a cause and skips redundant logs. Without a number, uses the PR you just worked on or the current branch's. When the PR caused it and you approve, fixes it with a local commit on the PR branch. It never pushes. |
| `/ssak-babysit [owner/repo] [pr#]` | Shows a PR verdict from CI checks, unresolved review threads and base conflicts. Without a number, uses the PR you just worked on or the current branch's. Lists the next actions and waits for you to choose one. |
| `/ssak-deslop [base-branch] [--report-only]` | Finds unnecessary code in the current branch's committed diff against its base and shows the evidence for each cleanup. After your approval, it preserves behavior, runs scoped checks, and makes a local commit. Use `--report-only` to stop after the plan. |
| `/ssak-digest [today\|week\|<period>]` | Summarizes your recent commits, merged and open PRs, and local worktrees for a standup. Defaults to the past week and runs read-only. |
| `/ssak-respond [pr#]` | Answers the review comments on your own PR. Sorts each unresolved thread into fix, answer or decline, fixes the code with local commits after you approve the plan, then posts a reply in each thread after you approve the drafts. Without a number, uses the current branch's PR. It never pushes and never resolves a thread. |
| `/ssak-conflict [base-branch] [--rebase]` | Previews merge conflicts on your current branch using local refs. If there are conflicts, it shows how to preserve both sides' intent and asks for approval. It saves a local backup ref before merging or rebasing, runs scoped checks, and finishes locally. Requires Git 2.38 or newer. |
| `/ssak-contrib <owner/repo> <issue#>` | Contributes to an open source repo by its rules and AI policy, then opens a draft PR after you approve. Checks the branch name and each outgoing commit against declared project rules before draft approval. |
| `/ssak-contrib <owner/repo> [--find]` | Lists beginner-friendly issues nobody has taken. A repo with no issue does the same. |
| `/ssak-release [patch\|minor\|major\|<version>] [--pr]` | Prepares a release using the repo’s rules. Proposes a version, grouped notes and exact file changes before asking for approval. Creates a local release commit after approval. With `--pr`, asks separately before pushing the branch and opening a draft PR. Checks the branch name and each outgoing commit against declared project rules before draft approval. |
| `/ssak-retro [--scope repo\|skills\|session]` | Reviews observed rework, failures and blockers from the current session by default. Proposes specific changes to checks, repo rules or skills, and applies only the edits you approve. |
| `/ssak-clean-up [id...]` | Removes worktrees, branches and leftover handoff files the skills left behind. Asks first. |

In Claude Code a command may show as `/ssak-ssak:ssak-issue`. In Codex and Antigravity, ask by name, e.g. "use ssak-issue --find".
