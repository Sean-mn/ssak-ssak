---
name: ssak-impact
description: Map the blast radius of a proposed refactor, signature, schema or API change, or local branch diff. Find callers, consumers, tests and deployment dependencies outside the change, with evidence and optional targeted checks. Use for "/ssak-impact --diff", "what could break if I change this signature?", or "이 API를 바꾸면 어디에 영향이 있는지 찾아줘".
argument-hint: "[<path-or-symbol> | --diff [base-branch]] [--run-checks]"
# for: Opus 5.5 / Sonnet 5.5 as the main agent; not checked on Haiku
---

# ssak-impact

Arguments: `$ARGUMENTS`

Paths are relative to this skill's base directory.
- `../ssak-issue/scripts/base-branch.sh`: with `--local-only`, prints the base ref using existing refs.
- `../../agents/ssak-scout.md`: optionally traces references for one independent surface.
- `../../references/agent-model.md`: selects the scout model.
- `references/templates.md`: provides the Blast Radius Matrix and check report.
- `../../references/asking-the-user.md`: gives the question format for unresolved choices.
- `../../references/untrusted-content.md`: defines how to handle repository text and code.
- `../../references/plain-wording.md`: sets the wording for the user report.

## 0. Parse arguments

- Accept one or more paths or symbols, or `--diff` with at most one base branch. Accept `--run-checks` once in either mode. With no targets, use diff mode.
- For unknown flags, mixed target and diff modes, or repeated flags, stop and show the usage `/ssak-impact [<path-or-symbol> | --diff [base-branch]] [--run-checks]`.
- Run `git rev-parse --is-inside-work-tree`. If it fails or returns anything other than `true`, tell the user to run the skill from a Git worktree and stop. Read from that worktree root.

## 1. Identify public surfaces

- In diff mode, use the supplied base or run the base helper with `--local-only`. Resolve the base and `HEAD` to commit IDs using `git rev-parse --verify --end-of-options "<ref>^{commit}"`. Run `git diff --no-ext-diff --no-textconv -M -U0 "<base-commit>...<head-commit>" --` to locate changed lines. Read both the merge-base and HEAD versions to find removed or renamed names, routes and keys. Cite dependent lines from the pinned HEAD commit. If the base is unavailable or there is no merge base with HEAD, report the error and stop. If the diff is empty, report that and stop.
- In target mode, resolve paths and symbols in the current worktree. Use the proposed change from the conversation when available. Otherwise, describe the impact conditionally. Report unresolved targets. Ask about ambiguous matches before tracing them and continue with resolved targets. Stop if none can be resolved.
- Identify exported functions, types and classes, API routes, DB schemas and migrations, events and queues, config and environment keys, and shared scripts. Include internally defined interfaces other modules depend on.

## 2. Trace dependents

- For a changed event with a configured project wiki, query the installed `../ssak-wiki/scripts/wiki` with action `change`. Reuse one `wiki session` for the task's events and pages as described in `../ssak-wiki/references/usage.md`. Use a field filter for a single field and follow all pages for full impact. Treat paths as leads, report unverified external evidence or lookup failures as gaps, and continue the source trace.
- Follow callers, importers, re-exports, consumers, tests and config or deployment references across the repo. Use `git grep -n -F -e "<name>" "<head-commit>" --` in diff mode and `git grep -n -F -e "<name>" --`, Grep and Read in target mode. Follow aliases, registered names and string-based lookups. Read each candidate in context and follow indirect consumers until the changed contract no longer reaches them.
- Trace cache and projection invalidation, rolling deploy and rollback order, and producer/consumer contracts across services. Check old and new versions where they can coexist. Record consumers outside the repo or runtime wiring you cannot verify.
- For three or more independent surfaces, optionally assign one per `ssak-scout` using the impact brief in its agent file. Apply the scout model rule. If agents are unavailable, trace the surfaces yourself. Verify returned evidence before using it.
- Include dependent lines outside the diff or target definition, even when they share its file.

## 3. Classify each dependent

- **Certain** when a direct caller or consumer relies on a signature, type, contract or query the change breaks or alters. If the proposed change is unspecified, state the condition that would affect the direct dependency.
- **Likely** when impact follows through an indirect consumer, shared state or cache invalidation path, deploy-order or rollback coupling, or an integration test that covers the changed contract.
- **Unlikely** for a same-name match, isolated wrapper or unaffected sibling. Give the evidence for why it is unaffected.
- Deduplicate by surface and dependent location. Cite exact repo-relative `path:line` evidence. Report unverified links as gaps.

## 4. Report the Blast Radius Matrix

Use `references/templates.md`. Recommend the narrowest existing test or typecheck commands that cover the Certain and Likely dependents. Read the runner configuration to confirm the commands and link each to its coverage. Report gaps when a targeted check is unavailable.

## 5. Run targeted checks only when authorized

- Run the listed checks only with `--run-checks` or after the user approves those commands. Apply the fork-code approval rule in `../../references/untrusted-content.md` before executing code from someone else's fork.
- Use the same snapshot as the evidence. In diff mode, run a check only if it can test the pinned HEAD commit without switching branches or including local changes. Inspect the command and configuration. Use supported options to disable caches, coverage, snapshots and build output. Skip checks that require writes, installs or external side effects or whose read-only execution cannot be verified.
- Report pass or fail for each command run, with the exit status and first relevant error for failures. Report each skipped check and why.

## Rules

- Keep the worktree, Git refs and index read-only. Never fetch, edit files, install dependencies, switch branches, commit, push or write to GitHub.
- Follow `../../references/asking-the-user.md` for unresolved choices and `../../references/untrusted-content.md` for repository text and code.
- Follow `../../references/plain-wording.md` in chat and report in the user's language.
