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
| Subagents | `agents/*.md` | One job each, with `model: inherit` and fixed effort and tools in frontmatter; [`references/agent-model.md`](../references/agent-model.md) defines model selection. They report back in a fixed English format. |
| Manifests | `.claude-plugin/`, `.codex-plugin/`, `.antigravity-plugin/`, `.agents/plugins/` | Plugin and marketplace metadata. Claude Code finds `agents/` and `skills/` on its own; Codex reads `skills` from its manifest; Antigravity finds `skills/` and `agents/` at the plugin root from `.antigravity-plugin/plugin.json`. |

Skills share scripts across folders. `ssak-contrib` uses `ssak-issue`'s
`find-issues.sh`, `verify-preflight.sh` and `common.sh`, `ssak-conflict` calls its `base-branch.sh` with
`--local-only`, `ssak-pr` and `ssak-deslop` use `ssak-issue`'s `base-branch.sh` (`ssak-pr` also uses `ssak-contrib`'s `open-pr.sh`),
and `ssak-issue` and `ssak-review` call `ssak-clean-up`'s `cleanup.sh`. Paths in a skill are relative to its own folder.

## Subagents

| Agent | Used by | Model / effort | Writes files | Job |
| --- | --- | --- | --- | --- |
| `ssak-worker` | ssak-issue (2+ issues) | primary / medium | yes, in its worktree | Implements one issue or a coupled group, commits, reworks on FAIL. |
| `ssak-simplifier` | ssak-deslop (multi-file cleanup) | primary / medium | yes, in the current worktree | Applies an approved branch cleanup, runs scoped checks, and makes one local commit. |
| `ssak-verifier` | ssak-issue, ssak-contrib | primary / high | no | Checks requirements, runs applicable test/build/lint checks, checks for extra code ([`references/lean-change.md`](../references/lean-change.md)), returns PASS or FAIL. |
| `ssak-scout` | ssak-issue (2+ issues), ssak-impact (optional for 3+ independent surfaces) | fast tier / medium | no | Maps an issue to the code it would change or traces dependents of one public surface. |
| `ssak-reviewer` | ssak-review (2+ PRs) | primary / session | no | Reviews one PR in its worktree using the shared checklist and returns the report. Starts without CLAUDE.md. |
| `ssak-refuter` | ssak-review at `xhigh` | primary / medium | no | Tries to disprove up to four related Critical or High findings. Starts without CLAUDE.md. |
| `ssak-security-reviewer` | ssak-review with `--security` or at `xhigh` on high-risk PRs | primary / high | no | Checks the selected diff and directly affected code for security regressions. Starts without CLAUDE.md. |
| `ssak-debugger` | ssak-ci-doctor (multiple failing jobs or large logs) | primary / medium | no | Finds and classifies the first real CI error for one failing job group. Starts without CLAUDE.md. |

The shared [agent model policy](../references/agent-model.md) keeps code writing and judgment
on the primary model. In user-requested fast or low-cost mode, the fast tier can also
handle mechanical tasks. Effort controls review and verification depth.

When an agent is not registered (e.g. in Codex), the skill reads the agent file and
passes its instructions with the brief to a general-purpose subagent. Subagents cannot
launch subagents, so the main agent runs every fan-out (scouts, workers, verifiers,
refuters, security reviewers, debuggers and simplifiers).

## Where work happens

| Skill | Location | Created by | Removed by |
| --- | --- | --- | --- |
| ssak-issue | `.claude/worktrees/ssak-issue-<n>` on the repo's branch convention (default `ssak/issue-<n>`) | `make-worktrees.sh` | `cleanup.sh remove --keep-branch issue-<n>` |
| ssak-pr | Current worktree and existing local branches | | |
| ssak-review | `.claude/worktrees/ssak-review-<pr>`, detached at the PR head | `pr-worktree.sh` | `cleanup.sh remove review-<pr>` |
| ssak-contrib | a clone next to the current repo (or the current repo if it already is one), an approved branch (default `ssak/contrib-<n>`) | `setup-fork.sh` | `/ssak-clean-up` run inside that clone for default names; custom branches remain with the user |
| ssak-conflict | the current worktree on a clean, attached branch | existing worktree | kept |
| ssak-deslop | current worktree and branch | existing worktree | left in place |

The scripts add `.claude/worktrees/` to `.git/info/exclude`, so worktrees never show in
the main checkout's `git status`. Agents assigned a separate worktree do their
work there.

## Flows

**ssak-clarify**: read a GitHub issue or free-text idea → inspect relevant repo files
→ ask about open decisions in up to three rounds → present the acceptance criteria,
non-goals and verification plan → with `--issue`, show a GitHub issue draft in chat.
The main agent does this read-only and suggests how to hand the spec to
`/ssak-issue` or start implementation.

**ssak-issue**, two or more issues: check dependencies ("blocked by" links, "depends on
#N") → scout each issue → group coupled and dependent issues → show each plan and settle any open decisions → one worker per group in parallel → a fresh verifier per issue → up to 2 reworks on FAIL →
release each eligible worktree, keep branches → with `--pr`, PR drafts, user confirms → `open-pr.sh`
opens a draft PR per PASS issue → final report. With one issue the main agent does the
work itself, with the same planning step, and still runs a verifier. With `--headless`, workers run as background `claude -p` sessions that
follow the calling session's permissions. Verifiers stay subagents either way. The
worker (or the main agent with one issue) runs checks scoped to the files or modules it touched.
The shared [context reader](../context/README.md) reads current source ranges and selects evidence from captured searches or checks before output enters the conversation. A worktree-local checkpoint carries decisions, outstanding work and log references across compaction and worker replacement. Both subagents and headless sessions receive the same reader path.
For rework, a worker using at least 75% of its context window, or with unknown usage, hands the issue
to a fresh session in the same worktree. The handoff carries the starting commit, approved
decisions and verifier findings. The plan lists observable completion criteria.
For shared behavior, the verifier checks the items on a final branch that contains all
verified prerequisite commits. An independent worktree can be released after its own
verification and rework. A prerequisite also waits until each direct dependent contains
its verified commit. The final worktree stays through the shared checks and rework.

**ssak-pr** runs on existing commits. It checks the checkout and base, validates
the ancestry of each branch in a stack and gathers the changes and verification
evidence for each PR. The user approves the complete drafts. The skill rechecks
the approved commits, then calls `open-pr.sh --new-only` bottom-up and reports
the URLs.

**ssak-review**: `pr-worktree.sh` → for a PR from someone else's fork, ask before
running its code (read only otherwise) → `prior-review.sh` for all pages of review history and `review-scope.sh` to compare the recorded target and merge base →
use the [shared review checklist](../skills/ssak-review/references/review-checklist.md)
at the chosen effort (one reviewer per PR when there are several) → run the security
pass when triggered → at `xhigh`, refute cross-file Critical and High findings in
batches of up to four per file or module, with at most three refuters active across all
PRs → cleanup → chat report, or with `--comment` one review per new finding through
`post-review.sh` plus the chat report.

On re-review, verify each earlier comment at HEAD. Look for new findings only in the
hunks changed since the reviewed SHA and their directly affected callers or consumers.
Use the full PR diff with `--full`, when the base name or merge base changed, or when the previous scope cannot be confirmed. The
`ssak-security-reviewer` uses the same selected diff. `--security` requests it at any
effort. At `xhigh`, changed authentication, permissions, payments, migrations or
schemas, secrets or environment configuration, CI workflows and external input
parsers trigger it automatically.

**ssak-impact**: resolve paths or symbols in the current worktree, or compare the branch
against a base with a three-dot diff. The default base uses existing refs through
`base-branch.sh --local-only`. Trace consumers outside the edit or diff → report a
Blast Radius Matrix with Certain, Likely and Unlikely dependents → with
`--run-checks` or user approval, run read-only checks for Certain and Likely dependents.

**ssak-contrib**: `guidelines.sh` and `issue-status.sh` (read only) → pre-flight
summary, user confirms → `setup-fork.sh` → implement, run scoped checks and commit →
verifier with the repo's rules and approved Dev commands → PR draft, user confirms →
`open-pr.sh` opens a draft PR.

**Verification for ssak-issue and ssak-contrib**. The main agent gathers the repo's
test, build and lint commands, declared support floors, and existing test kinds and
folders once and passes them to the verifier. The verifier uses `verify-preflight.sh`
to confirm the committed head, refuse tracked worktree changes, check for conflicts with the latest base, summarize the
diff, flag added debug leftovers and list root support-floor files. The verifier checks that test assertions cover the changed behavior and credits existing regression tests. It runs
the applicable full checks on the committed branch. It skips the full test suite,
build and dependency installation for non-runtime changes. Each Docker verification uses its own
Compose project and build tag, including concurrent attempts for the same issue.
On rework, a fresh verifier uses the previous PASS evidence, FAIL reasons and rework
range. It checks the fixes and the rework diff for regressions, runs affected checks,
and reruns the full suite when the changed runtime logic requires it.

**ssak-release**: `release-info.sh` reads the worktree, reachable semver tags, commits,
version manifests and release files → version and grouped notes draft, user confirms →
release branch, approved version and changelog changes, repo checks, local commit →
with `--pr`, user separately approves the push and draft PR through `open-pr.sh`.
The skill never tags, publishes or merges.

**ssak-ci-doctor**: group failing checks by workflow and base job name → read annotations
first → read logs from one or two representative jobs when needed → diagnose distinct
groups in parallel with one read-only debugger per group, also used for one group with
several jobs or a large log →
skip logs for matrix jobs with the same confirmed error → report each cause as PR, Base,
Flaky, Config or Unclear and suggest a fix → for PR causes, user confirms → fix and a
local commit on the PR branch (never pushed).

**ssak-babysit**: `pr-status.sh` reads PR metadata, CI checks and unresolved review
threads → status verdict and dashboard → user chooses which follow-up to start.
CI diagnosis goes through `ssak-ci-doctor`, and review threads on the user's own PR go
through `ssak-respond`. Each follow-up keeps its own approval steps for fixes and replies.
Base conflicts get a read-only inspection and a suggested resolution.

**ssak-deslop** works from the committed branch diff against its base. It uses
[`references/lean-change.md`](../references/lean-change.md) to build an evidence-backed
plan. `--report-only` ends at the plan. After the user approves, the main agent or
`ssak-simplifier` edits only the approved changed lines, runs scoped checks, and makes
one local commit.

**ssak-respond**: `review-threads.sh` lists the unresolved review threads of the user's
own PR → read the diff hunks for open threads and files named in review bodies
→ sort each into fix, already fixed, answer, decline or ask → plan, user
confirms → fixes as local commits on the PR branch (never pushed) → reply drafts, user
pushes and confirms → `post-replies.sh` posts one reply per thread.

**ssak-conflict**: `conflict-prep.sh scan` previews the merge using local refs →
stop if clean → inspect both sides → resolution plan, user confirms →
`conflict-prep.sh backup` → merge by default or rebase with approval → resolve →
`conflict-prep.sh check-resolved` and scoped checks → finish locally and report
the backup ref.

**ssak-retro**: session events, recent branch history and repo rules → identify the
check, repo rule or skill that owns each issue → show up to five exact edits with
evidence and expected savings → user picks which edits to apply → verify those edits.
Follows up on the rule proposals from ssak-issue and ssak-review and records one-off
issues that need no change. Runs in the current checkout, with writes gated by explicit
approval of the reported edits.

**ssak-digest**: `digest.sh` reads authored commits across local branches, recent
merged and open PRs when GitHub is available, and the local worktree inventory. The
skill groups that data into a standup digest in the user’s language.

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
- `conflict-prep.sh` refuses a dirty worktree, detached HEAD or protected branch at
  scan time. The scan uses temporary Git objects and skips fetching. The backup
  creates a local ref under `refs/ssak/conflict-backup/`. The resolution check
  finds unmerged index entries and markers in staged and working-tree files.
- Every draft path checks the actual branch name and every outgoing commit against declared project conventions before approval. `open-pr.sh` checks the branch tip against the approved full SHA and pushes that immutable commit. It checks the effective push URL and accepts exactly one for the target
  GitHub repository. `ssak-contrib` uses a verified fork for contributions to another
  owner's repo. The script refuses base and default branches and always creates
  draft PRs with regular pushes. By default it reuses a user's own open PR. With
  `--new-only`, it requires a same-repo head and refuses any open PR from that head.
- `cleanup.sh` re-checks every id before removing it and skips RISKY items unless
  `--force`.
- `make-worktrees.sh` is the only way ssak-issue creates worktrees, so branch names
  follow the repo's convention.

Codex and Antigravity prompt hooks read [trusted project rules](project-rules.md) before edits.
