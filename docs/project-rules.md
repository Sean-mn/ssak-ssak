# Reusing Claude project rules

Codex and Antigravity can use a reviewed snapshot of the project's existing
`.claude/rules/**/*.md`. Claude Code loads these files natively.

Install Python 3.9+ with PyYAML and wcmatch in the interpreter used by the hook
(`python` on Windows and for Antigravity, `python3` for Codex on Unix).
For example, run `python -m pip install PyYAML wcmatch` in that environment.
Install the plugin and enable its hook in the host. Codex asks you to review
the hook in `/hooks`.

After reviewing the committed rules in the trusted checkout, run:

```sh
git config --local ssak.rulesTree "$(git rev-parse --verify HEAD:.claude/rules)"
```

The setting pins the exact Git tree for this clone and its linked worktrees.
Update it after reviewing a rules change. A checkout, local edit, or PR cannot
replace the pinned content. Only regular Markdown blobs from this tree load.
Remove the setting with `git config --local --unset ssak.rulesTree`.

Codex uses UserPromptSubmit and Antigravity uses the first PreInvocation.
Project-wide rules enter the prompt with rules matching literal target paths,
including quoted paths with spaces. Specify targets relative to the session
working directory or as absolute paths. Patterns are relative to the repository
root and support YAML path lists, globstar and brace alternatives.

When the agent discovers another target, the hook gives it a read-only
`--paths` command to run before composing the edit. This step needs shell
permission and depends on the agent following the instruction. Hooks do not
intercept every filesystem write. User-level, symlinked and nested project
rule directories are outside this integration's scope.
