# Architecture

ssak-ssak is a set of instructions plus small scripts. The main agent (Claude Code,
Codex or Antigravity) reads a `SKILL.md`, runs its scripts for anything that must be exact or safe,
and hands parts of the work to subagents defined in `agents/`.

## Layers

| Layer | Files | Job |
| --- | --- | --- |
| Skill | `skills/<name>/SKILL.md` | The steps the main agent follows: parse arguments, ask, run scripts, launch subagents, report. |
| References | `skills/<name>/references/*.md` | Templates the skill fills in: agent briefs, report and comment formats, checklists. Loaded only when a step needs them. |
| Scripts | `skills/<name>/scripts/*.sh` | Everything that must be deterministic or must refuse unsafe input: creating worktrees, finding issues, posting reviews, pushing, cleanup. |
| Subagents | `agents/*.md` | One job each, with `model: inherit` and fixed effort and tools in frontmatter; [`references/agent-model.md`](../references/agent-model.md) picks the model, and puts the scout on Sonnet 5.5. They report back in a fixed English format. |
| Manifests | `.claude-plugin/`, `.codex-plugin/`, `.antigravity-plugin/`, `.agents/plugins/` | Plugin and marketplace metadata. Claude Code finds `agents/` and `skills/` on its own; Codex reads `skills` from its manifest; Antigravity finds `skills/` and `agents/` at the plugin root from `.antigravity-plugin/plugin.json`. |

Skills share scripts across folders: `ssak-contrib` uses `ssak-issue`'s
`find-issues.sh` and `common.sh`. `ssak-issue` and `ssak-review` call
`ssak-clean-up`'s `cleanup.sh`. `ssak-pr` uses `ssak-issue`'s `base-branch.sh`
and `ssak-contrib`'s `open-pr.sh`. Paths in a skill are relative to its own folder.

## Subagents

| Agent | Used by | Model / effort | Writes files | Job |
| --- | --- | --- | --- | --- |
| `ssak-worker` | ssak-issue (2+ issues) | inherit / medium | yes, in its worktree | Implements one issue or a coupled group, commits, reworks on FAIL. |
| `ssak-verifier` | ssak-issue, ssak-contrib | inherit / high | no | Checks requirements, runs test/build/lint, checks for extra code ([`references/lean-change.md`](../references/lean-change.md)), returns PASS or FAIL. |
| `ssak-scout` | ssak-issue (2+ issues) | Sonnet 5.5, passed by the skill / medium | no | Maps an issue to the files and functions it would change, so coupled issues go to one worker. |
| `ssak-reviewer` | ssak-review (2+ PRs) | inherit / session | no | Reviews one PR in its worktree and returns the report. Starts without CLAUDE.md. |
| `ssak-refuter` | ssak-review at `xhigh` | inherit / medium | no | Tries to disprove one Critical or High finding. Starts without CLAUDE.md. |

When an agent is not registered (e.g. in Codex), the skill reads the agent file and
passes its instructions with the brief to a general-purpose subagent. Subagents cannot
launch subagents, so the main agent runs every fan-out (scouts, workers, verifiers,
refuters).

## Where work happens

| Skill | Location | Created by | Removed by |
| --- | --- | --- | --- |
| ssak-issue | `.claude/worktrees/ssak-issue-<n>` on the repo's branch convention (default `ssak/issue-<n>`) | `make-worktrees.sh` | `cleanup.sh remove --keep-branch issue-<n>` |
| ssak-pr | Current worktree and existing local branches | | |
| ssak-review | `.claude/worktrees/ssak-review-<pr>`, detached at the PR head | `pr-worktree.sh` | `cleanup.sh remove review-<pr>` |
| ssak-contrib | a clone next to the current repo (or the current repo if it already is one), branch `ssak/contrib-<n>` | `setup-fork.sh` | `/ssak-clean-up` run inside that clone |

The scripts add `.claude/worktrees/` to `.git/info/exclude`, so worktrees never show in
the main checkout's `git status`. Agents assigned a separate worktree do their
work there.

## Flows

**ssak-issue**, two or more issues: check dependencies ("blocked by" links, "depends on
#N") → scout each issue → group coupled and dependent issues → plan per issue,
user confirms → one worker per group in parallel → a fresh verifier per issue → up to 2 reworks on FAIL →
remove worktrees, keep branches → with `--pr`, PR drafts, user confirms → `open-pr.sh`
opens a draft PR per PASS issue → final report. With one issue the main agent does the
work itself, after the same plan and yes, and still runs a verifier. With `--herdr`, workers run as Claude Code panes
in Herdr instead of subagents; with `--headless`, as background `claude -p` sessions that
follow the calling session's permissions. Verifiers stay subagents either way. The
worker (or the main agent with one issue) runs only the checks for what it touched; the
project's full test, build and lint run once, in the verifier.

**ssak-pr** runs on existing commits. It checks the checkout and base, validates
the ancestry of each branch in a stack and gathers the changes and verification
evidence for each PR. The user approves the complete drafts. The skill rechecks
the approved commits, then calls `open-pr.sh --new-only` bottom-up and reports
the URLs.

**ssak-review**: `pr-worktree.sh` → for a PR from someone else's fork, ask before
running its code (read only otherwise) → `prior-review.sh` for what was already posted →
review at the chosen effort (one reviewer per PR
when there are several) → at `xhigh`, refuters for Critical and High findings → chat
report, or with `--comment` one review per finding through `post-review.sh` → cleanup.

**ssak-contrib**: `guidelines.sh` and `issue-status.sh` (read only) → pre-flight
summary, user confirms → `setup-fork.sh` → implement → verifier with the repo's rules →
PR draft, user confirms → `open-pr.sh` opens a draft PR.

**ssak-ci-doctor**: failing checks → annotations and logs → first real error of each →
PR-caused, base already failing, flaky or config → suggested fix → for PR causes, user
confirms → fix and a local commit on the PR branch (never pushed).

**ssak-respond**: `review-threads.sh` lists the unresolved review threads of the user's
own PR → sort each into fix, already fixed, answer, decline or ask → plan, user
confirms → fixes as local commits on the PR branch (never pushed) → reply drafts, user
pushes and confirms → `post-replies.sh` posts one reply per thread.

**ssak-orchestrate**: inside a Herdr pane only. Splits a sibling pane, starts Claude Code
there with the given model and effort, hands it the task with a report request →
waits in the background (`herdr agent wait`) while the main pane stays free → reports
the agent's report file when it appears (`--no-wait` skips the waiting); `list`, `read`
and `send` check on it.

**ssak-clean-up**: `cleanup.sh scan` marks each worktree and branch SAFE or RISKY →
user picks → `cleanup.sh remove`.

## Safety boundaries

The scripts are where the skills enforce safety, so a confused agent cannot get around
them:

- `pr-worktree.sh` says whether a PR head is in someone else's fork. The skill then
  asks before it installs, lints, builds or tests that code, and reviews by reading
  alone without a yes ([`references/untrusted-content.md`](../references/untrusted-content.md)).
- `post-review.sh` posts only `COMMENT` reviews, only on the current PR head, and only
  once per head: it checks every payload (one comment each, on a diff line) before it
  posts any. On a later head, `prior-review.sh` lists the earlier comments so the
  skill posts only new findings.
- `post-replies.sh` replies only in unresolved review threads of the user's own open
  PR, never twice in a row in one thread, and refuses a reply that names a commit not
  on the PR yet. It never pushes and never resolves a thread.
- `open-pr.sh` checks the effective push URL and accepts exactly one for the target
  GitHub repository. `ssak-contrib` uses a verified fork for contributions to another
  owner's repo. The script refuses base and default branches and always creates
  draft PRs with regular pushes. By default it reuses a user's own open PR. With
  `--new-only`, it requires a same-repo head and refuses any open PR from that head.
- `cleanup.sh` re-checks every id before removing it and skips RISKY items unless
  `--force`.
- `make-worktrees.sh` is the only way ssak-issue creates worktrees, so branch names
  follow the repo's convention.
