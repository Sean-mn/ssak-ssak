# Status dashboard

Fill in the dashboard in the user's language. Keep the verdict keywords as written.

```
PR #<n> in <owner/repo> — <url>
PR Verdict — <READY|WAITING|ACTION_NEEDED|CLOSED|MERGED>
Reason — <why this verdict applies>
PR — <state>, <draft or ready for review>, <yours or by author>
Head — <sha>
Base — <base branch>
Merge — <mergeable>, <merge state>
Review — <review decision or no decision reported>
Checks — <n> passed, <n> failed, <n> cancelled, <n> pending
Failing or cancelled — <name and link for each, if present>
Pending — <name for each, if present>
Unresolved review threads — <n> open, <n> answered
Next actions
- <applicable action>
```

Omit empty check lists. Leave out **Next actions** for a closed or merged PR. For other PRs, use these actions in order:

1. Failed or cancelled checks → `/ssak-ci-doctor <owner/repo> <pr>`. Diagnose the failure first. The skill asks before fixing PR-caused failures and commits fixes locally.
2. Open review threads → `/ssak-respond <pr>` for your PR in its repository checkout. Read the threads and show the plan first. The skill asks before making fixes and asks again before posting replies. For someone else's PR, report that its author can address the threads. If the checkout is missing or belongs to a different repo, tell the user which repo the command needs.
3. Base conflicts → inspect the PR and base with read-only commands, then suggest how to resolve the conflicts on the PR branch. Use the base named in the dashboard.
4. Pending checks, answered threads or unknown mergeability → wait for the checks, reviewer or GitHub mergeability result, as applicable. The user can run the dashboard again.
5. No action to start → report any remaining draft, review or merge gate. If there is no gate, say the checks and threads need no follow-up.
