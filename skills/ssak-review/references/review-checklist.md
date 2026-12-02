# ssak-review checklist

Use this checklist for one PR at the requested effort. Work from the given PR head worktree. Paths in the checklist are relative to the skill directory. If an open decision needs the user, give the question and options to the main agent.

## Gather

1. Run the independent reads in parallel from the PR worktree:
   - `gh pr view <pr> --json number,title,body,author,baseRefName,baseRefOid,headRefName,headRefOid,files,additions,deletions,url,closingIssuesReferences` for the PR's intent and changed files. If the head differs from the checked-out head, stop reviewing that PR and report the mismatch.
   - `bash <skill dir>/scripts/prior-review.sh <pr>` for prior reviews and threads you started. Keep the last reviewed SHA and URL and every `comment` line. `none` means this is the first review.
   - `gh pr checks <pr>` for CI results. If unavailable, report that in Checks.
   If PR metadata or prior reviews cannot be read, stop reviewing that PR and report the failed read.
2. Read the team rules that exist in the worktree: `CLAUDE.md`, `AGENTS.md`, `GEMINI.md`, `CONTRIBUTING.md`, `.github/PULL_REQUEST_TEMPLATE*`, `.editorconfig`, lint and formatter configs. For a fork PR, take any rule file modified by the PR from the base instead: `gh api "repos/{owner}/{repo}/contents/<path>?ref=<base>" -H "Accept: application/vnd.github.raw"`.
3. Read each linked issue with `gh issue view <n> --json title,body`. Its requirements are part of the PR's intent. With no linked issue, use the PR's title and body. Report any linked issue you could not read.

## Choose the scope

- Capture the base name, base OID and head OID from the same metadata response. If the base object is missing locally, fetch the base branch from the PR repository; keep using the captured OIDs. For an earlier review without `--full`, run `bash <skill dir>/scripts/review-scope.sh select <pr> <head-oid> <base-name> <base-oid> <prior-review-sha> <prior-review-url>`. A missing local record (including older reviews), changed target, changed merge base or rewritten history requires the full PR diff. Pass the three captured values back to the main agent.
- Only for an `incremental <sha>` result, save the output of `git -C "<worktree>" diff --no-ext-diff --no-textconv <sha>..HEAD --` to a temp file outside the worktree. On success, use it as the **incremental** scope. Review only its changed hunks and their directly impacted callers or consumers. An empty diff means there are no new hunks to review. Check earlier comments at current HEAD in either case.
- Use the **full** PR scope on a first review, with `--full`, or when the scope helper requests it, its check fails, or the incremental diff fails. Discard any partial incremental diff after an error. Save `gh pr diff <pr>` to a temp file outside the worktree. If the full diff is unavailable, stop reviewing that PR and say why.
- Read the selected diff file in parts through its end. Command output may truncate long diffs. Keep the selected diff path for a security reviewer when requested. In Checks, name the scope and why a re-review fell back to the full diff, if it did.
- A finding must point to a changed hunk in scope or code that the hunk now breaks. For a full review, cover every changed file in the PR metadata. For an incremental review, cover every changed file in the selected diff. Review each hunk regardless of size. Only generated files, lockfiles, vendored code and binaries may go unread. Name them and the reason in Checks. For inline comments, use the current PR diff's right-side line ranges. Check candidates against that PR's file patches when the selected diff is incremental. Put findings without a right-side line in the review body.

## Verify earlier comments

Check every earlier comment against current HEAD, even outside the incremental scope and with `--full`. Read the current code and follow moved lines or renamed files when needed. Read the full comment when its excerpt does not identify the claim.

- **Fixed**. The problem is gone at HEAD. An `outdated` or `resolved` thread by itself is not evidence.
- **Still open**. The same problem remains, even if the line moved or the thread was resolved.
- **New**. A finding distinct from every earlier comment.

Number, count and post only new findings. List fixed and still-open comments in Earlier review, with their URLs. Name still-open findings with open threads in the verdict.

## Review by effort

| Effort | Context read | Commands run | Severities reported |
|---|---|---|---|
| low | The diff only | Lint on changed files | Critical, High |
| medium | Diff plus the full changed functions and their direct callers | Lint, type check or build | All, including Low |
| high | Also config, migrations, call sites across the repo, and related tests | Also the tests related to the change | All, including Low |
| xhigh | Same as high | Also the full test suite | All, including Low |

The effort sets the maximum depth. On an incremental review, read context only to judge the scoped hunks and their directly impacted callers or consumers, and to verify earlier comments. At every effort, read the current code needed to verify those comments. Run a command only if its result could change the review:

- **Tests and build**: run them only when the scoped diff can change runtime behavior. Skip them for docs, comments, private renames covered by the type check, formatting, test-only changes already checked by CI, CI or editor config that does not feed the build, and version bumps whose changelog shows no breaking change.
- **CI already ran it**: cite a passing lint, build or test check on the PR head and skip the local run. For a failed check, read its log instead of rerunning it.
- **Read-only fork PR**: until the user permits running fork PR code, start with reads and CI results. When the main agent reviews one PR directly, ask only if a local check remains after applying the effort and CI rules. For a reviewer subagent, the permission in the brief is final. In read-only mode, write `skipped: fork PR, read only` for each check with no CI result.
- Install dependencies from the lockfile only when a remaining command needs them.
- Run a long command in the background if the Bash tool supports it. Read code while it runs and wait for the result before delivering.

Skip local checks when the incremental diff is empty. In Checks, report which commands you skipped and why.

At every effort, look in this order:

1. **Production impact**. Look for data loss or corruption, security flaws, outages and crashes, missing error handling on external calls, breaking changes to APIs, schemas, migrations, env vars or config, hot-path regressions, races and irreversible operations without a guard.
   - **Stale state**. Find what invalidates cached state, a projection or an earlier decision when its inputs change.
   - **Deploy order and rollback**. Check that old and new versions can run side by side and roll back when permissions, ACLs, topics, tables, columns or stored data change.
   - **Service contracts**. Check that producers and consumers agree on fields, flags and events.
   Read and cite the code a finding depends on. At `low`, report a new finding only when the diff alone shows it.
2. **Correctness**. Check the PR against its stated intent and linked issue requirements. Look for edge cases and regressions in touched behavior. Report a missing test as Medium when behavior changed, the repo tests that area, and a search finds no test that covers the change. A change with no runtime effect needs no test.
3. **Lint and team rules**. Report lint errors on changed lines and cite the file for each stated rule violation. Put lint errors on unchanged lines under Pre-existing.
4. **Extra code**. Use `../../references/lean-change.md` for duplicates, unnecessary dependencies, compatibility code below the declared support floor, dead code and debug leftovers. Report each as Medium when you have evidence. Cite the existing helper for a duplicate and the file and line that declares the support floor for a compatibility finding.

Report findings with a concrete failure scenario. Exclude style preferences with no stated rule, unaffected code and speculation. At `high` and `xhigh`, re-read the evidence behind each finding and drop any unsupported finding.

## Security handoff

- With `--security`, give the main agent the selected diff path and scope for a security pass.
- Otherwise, do this only at `xhigh`. Look for high-risk surfaces in the PR's changed-file list and the hunks already read. Use what is already gathered. High-risk surfaces are authentication, permissions, payments, migrations or schemas, secrets or environment configuration, CI workflows, and external input parsers. If any are touched, give the main agent their paths and categories, plus the selected diff path and scope.
- If neither trigger applies, report no handoff.
