# ssak-issue templates

Replace `<...>` with real values.

## Plan (to the user, before any work)
Write it in the user's language. One block per issue; for a coupled group, one block per issue and the group line on each.
```
## ssak-issue plan (base: <base>)

### #<num> <title>
- **Asks for**: <what the issue wants, one or two lines>
- **Change**: <files or functions, as `path` or `path:function`>
- **How**: <the approach, one to three lines; the other option and why not, if there was one>
- **Completion criteria**
  - [ ] <observable issue outcome, one item per criterion>
- **Checks**: <tests to add or run, build, lint>
- **Branch**: <branch> · **Group**: <alone / with #<num>: why> · **Effort**: <with --headless; omit otherwise>
```
After the issue blocks, add one checklist per shared behavior when applicable:
```
### Shared completion criteria (#<issues>, final branch <branch>)
- [ ] <observable outcome that depends on these issues working together>
```
Then ask whether to go ahead, with every open question and the agent model question in the same call.

## Scout brief (ssak-scout)
```
Map issue #<num> to the code it would change.
- worktree: <worktree path>  (at base <base>; read only)
- read the issue: gh issue view <num> --comments
Answer in your defined report format.
```

## Instructions to include in every worker brief

Copy these instructions into each implementation and rework prompt, including prompts sent directly to a separate session.

> Start with the paths and symbols in the plan, scout map or FAIL findings. For an unfamiliar area, list candidate paths and matching lines first. Read the relevant functions and callers, then widen the search only when those reads leave a question open. Limit broad tool output before it enters the conversation.
>
> In your report, include the fraction of this session's context window used if the harness shows it, or `unknown` otherwise.

## Worker brief (ssak-worker)
```
Work on issue #<num>.
<instructions above>
- worktree: <worktree path>  (do all work inside it)
- branch: <branch>  (base: <base>)
- commit format: <the repo's commit format, e.g. fix(api): <summary> (#<num>)>
- read the issue: gh issue view <num> --comments
- scout map (a starting point, check it yourself; omit the line if there is none):
<full scout report>
- Plan (approved by the user; follow it):
<the issue's plan block, with the user's changes>
- User decisions (the user's answers to open questions; "go with your recommendation" if they said so; omit if none):
<answers>
Implement it, commit, then answer in your defined report format.
```

## Coupled worker brief (ssak-worker)
```
Work on coupled issues #<num>, #<num>... in this order. <why they are coupled, one line>
<instructions above>
- #<num>: worktree <worktree path>, branch <branch>, base <base>
- #<num>: worktree <worktree path>, branch <branch>, base <base or "stacked on <earlier branch>">
Commit format: <the repo's commit format, e.g. fix(api): <summary> (#<num>)>
Scout maps (a starting point, check them yourself; omit for issues without one):
<full scout report per issue>
Plan (approved by the user; follow it):
<each issue's plan block, with the user's changes>
Shared completion criteria (omit if none):
<approved shared checklist, contributing issues and final branch>
User decisions (the user's answers to open questions; omit if none):
<answers>
For a stacked issue, first run git -C "<its worktree>" merge --ff-only <earlier branch> after the earlier issue is committed.
Do each issue only in its own worktree, commit it there, then answer with one report per issue in your defined format.
```

## Headless worker brief (file read by a `claude -p` session)
```
You are the ssak-worker. Read <absolute path of ../../agents/ssak-worker.md> and follow it as your instructions.
<the Worker brief or Coupled worker brief above, filled in>
Nobody can answer you during this run: when you need a decision, or a command is denied, stop and report BLOCKED with the question or the denied command.
When done, write your report in that file's report format to <main repo>/.claude/worktrees/ssak-issue-<num>.report.md (one file per issue for a coupled group), then reply only "REPORTED". Write nothing else outside your worktree.
```

## Verifier brief (ssak-verifier)
```
Verify issue #<num>.
- worktree: <worktree path>
- branch: <branch>, base: <base>
- expected head: <committed head SHA>
- Shared completion criteria (only on the final branch after prerequisite checks):
  <approved checklist and included prerequisite issue numbers and verified SHAs>
- preflight script: <absolute path to scripts/verify-preflight.sh>
- repo verification context (from the shared base):
  - Test / build / lint: <full commands and scoped forms with sources>
  - Support floor: <declared minimums with file:line>
  - Existing tests: <kinds, frameworks and folders>
  - Stacked base: <declarations the stacked base changes, omit otherwise>
- Delta context (omit for a full verification):
  - Previous PASS checklist items: <items with evidence>
  - Previous FAIL reasons: <reasons with evidence>
  - Rework commit range: <previous verifier head>..<expected head>
- Plan (approved by the user; check the change follows it):
<the issue's plan block, with the user's changes>
- User decisions (the user's answers to open questions; omit if none):
<answers>
- worker report (for reference only, do not trust it as is):
<full worker report>
```

## Rework request (to ssak-worker)
```
Rework #<num> (attempt <k>/2).
<instructions above>
- Existing worktree: <absolute path>, branch: <branch>, base: <base>, starting HEAD: <SHA supplied for verification>
- Approved plan and user decisions: <for this issue, including later decisions>
- FAIL findings: <each failure, its evidence, relevant path:line or symbol, and failing check if any>
- Commit format: <repo format>
Confirm the branch and HEAD before editing. Report BLOCKED if either differs. Fix the findings in this worktree, run the scoped checks, make a new commit and return your worker report.
```

## PR body (`--pr`, only when the repo has no PR template)
```
<what the PR changes and why, 2-4 sentences>

Closes #<num>

## Testing
<the commands the verifier ran and their results>
```

## PR draft (`--pr`, to the user, before pushing)
```
## PR draft for #<num>
**Title**: <title>
**Base**: <base>  ←  **Head**: <branch>  (opened as a draft)

<body>

**Conventions**: <branch and outgoing commit checks, count and rule sources>
**Approved head**: <full verified commit SHA>
**Commits**: <hash subject>, one per line
**Verification**: PASS after <k> reworks
```

## Final report (main agent to user)
```
## ssak-issue result (base: <base>)

| Issue | Result | Branch | Model | Reworks | Summary |
|---|---|---|---|---|---|
| #<num> | ✅ PASS / ❌ FAIL / ⛔ BLOCKED | <branch> | <the model that did the work, e.g. opus> | <0-2> | <one line> |

### Completion criteria
<repeat the approved items under their issue or shared group, in order>
- [x] <outcome> — PASS · <branch and tested SHA> · <check and result>
- [ ] <outcome> — FAIL or UNVERIFIED · <branch and SHA if known> · <failure evidence or reason>

### Needs attention
- #<num>: <FAIL reason, BLOCKED reason, verifier NOTE, "suspected pre-existing failure" items, commands the verifier marked `not run` and why>
- Overlapping files: <files changed by more than one issue branch; may conflict on merge. "none" if none>
- Stacked: <#<num> on #<num>: merge the earlier one first, or open its PR with --base <earlier branch>. "none" if none>

### Next steps
- PRs: <with --pr: #<num> <PR URL>, one per line, and the issues that got none and why / without --pr: git push -u origin <branch> && gh pr create --base <base branch name> --head <branch> --fill>
- worktrees: <removed IDs, branches kept / retained paths and reasons>
- delete the branches once pushed or merged: /ssak-clean-up for `ssak/*` branches, `git branch -d <branch>` for others
```
