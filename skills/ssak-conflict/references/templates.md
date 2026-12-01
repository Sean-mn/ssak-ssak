# ssak-conflict templates

Use the user's language. Keep paths, refs, commands and commit IDs as printed by Git.

## Resolution plan

```text
Resolution plan
Branch <branch> at <head SHA>
Base <ref> at <base SHA>
Strategy <merge (recommended by default) or rebase (requested with --rebase)>
History <existing commits preserved, or branch commits replayed with new IDs>
Sharing <known upstream or remote-tracking ref, any sharing question, and risk>

<conflicting path>
- Current branch intent <behavior or change, with commit>
- Base intent <behavior or change, with commit>
- Proposed result <behavior after resolution>

Checks <scoped commands proposed for approval>
Open decisions <each question with options and the recommended option first>
```

Repeat the file block for each conflicting path. Ask the user to approve the plan or
choose a different resolution or strategy. Wait for an answer.

## Final report

```text
<branch> <merged base, rebased onto base, or operation state if incomplete>
Local HEAD <commit SHA>
Resolved files <paths and what each resolution preserved>
Backup <ref> at <original SHA>
Checks <commands and results, including any skipped checks>
To publish <git push for the user to run when ready, with any rebase warning>
```

If the scan is clean, report the branch and base and say Git found no merge conflicts.
If an operation stops, give the last completed step, the reason and the backup ref
if one was created. Give the push command only after local completion.
