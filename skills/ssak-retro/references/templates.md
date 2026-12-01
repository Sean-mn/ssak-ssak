# Retro report templates

Use the user's language. Show up to five proposals in priority order and omit empty
optional sections. Cite a source for each proposal and each no-change finding.

## Retro Report

~~~markdown
## Retro Report

Scope: <session, repo or skills>
Evidence reviewed: <session events, branch history and relevant files>
Evidence unavailable: <source and reason, if applicable>

### 1. <short proposal title>

- **Evidence** — <observed friction and source>
- **Owning surface** — <category and target path, plus section or line if known>
- **Exact proposed diff or wording** — <paste-ready text with insertion or replacement point, or a diff>
- **Expected savings** — <which repeat checks, reworks, token use or mistakes the edit would reduce>

### No change needed

- <observed event and source> — <reason to leave it as is>
~~~

If no edit is supported, use “No edits proposed” in place of the numbered proposals.
If there are proposals, ask once which numbers to apply, with a recommended selection
and an option to apply none.

## After approved edits

~~~markdown
- Applied — <approved proposal numbers and changed paths>
- Verification — <commands and results, or why a relevant check could not run>
- Pending — <approved items still blocked and why, if any>
~~~
