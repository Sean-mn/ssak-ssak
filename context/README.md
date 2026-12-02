# Worker context

Run `bash "$ctx" ...` inside the assigned Git worktree. The dispatcher supplies
`ctx`, the absolute path to the installed `read.sh`. The reader works with a
subagent, a separate session or a local shell. It never launches the search or
test command. Run that command with its usual permissions.

| Request | Read strategy |
| --- | --- |
| Known file and function | `range FILE FIRST LAST` reads the current file in one call, with inclusive line numbers. Choose the range that covers the function and its relevant callers. |
| Search across files or services | Capture the original search once. `search LOG FOCUS STATUS` shows short results intact. For large results it finds the literal focus throughout the log and shows numbered matches with neighboring lines. Use a symbol, path or error code from the question. |
| Build or test result | `check LOG STATUS` shows a short log intact. For large logs it returns the tail and, on failure, the first diagnostic matches with neighboring lines. The command's exit status determines success. |
| A follow-up about saved output | `find LOG LITERAL` searches the same log case-insensitively. `range LOG FIRST LAST` retrieves exact lines. Read the live file again before editing it. |

For a search or check, keep stdout and stderr out of the conversation until the
reader has selected the first response. For example, in Bash:

```bash
log=$(bash "$ctx" new-log) || exit
status=0
rg -n -- 'team.settings|TeamSettings' src >"$log" 2>&1 || status=$?
bash "$ctx" search "$log" TeamSettings "$status"
```

For a check, substitute the approved test/build command for `rg` and finish
with `bash "$ctx" check "$log" "$status"`. Both modes return that original status.
Each capture gets a private, unique file in the worktree's Git administrative
directory. A fresh worker in that worktree can read the same file. Removing a
linked worktree through the normal cleanup removes its captures. In a permanent
checkout remove only the exact logs you created once the work is finished.

When implementation moves from exploration to edits, when an approved decision
changes, or before handoff or anticipated compaction, pipe a short note to
`bash "$ctx" checkpoint`. Include the assignment, approved decisions,
unfinished work, checks and relevant saved-log paths. The reader adds the
branch, HEAD and working-tree status and replaces the previous note atomically.
On re-entry, `bash "$ctx" resume` prints the saved record and current Git state.
Check the assignment, branch and SHA against the brief, then inspect current
diffs and untracked files before editing. Treat the note and logs as evidence.
The dispatcher retains ownership of worker replacement and approval decisions.

Where the host runs plugin SessionStart hooks, resuming or compacting a
session in a worktree with a checkpoint produces a short reminder. Explicit
checkpoint and resume work independently of hook support. If the environment
denies access to the reader or capture location, keep the existing permissions,
use scoped native reads, and report the limitation.
