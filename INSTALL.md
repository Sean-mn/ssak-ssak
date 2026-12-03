# Install ssak-ssak

Requires `git`, `bash` (Git Bash on Windows) and the [GitHub CLI](https://cli.github.com/) signed in with `gh auth login`.

Codex and Antigravity can reuse a project's existing `.claude/rules`. [Setup and supported paths](docs/project-rules.md).

## Claude Code

```
/plugin marketplace add Sean-mn/ssak-ssak
/plugin install ssak-ssak@ssak-ssak
```

Update with `/plugin marketplace update ssak-ssak`, then update the plugin from `/plugin` and restart.

## Codex

```bash
codex plugin marketplace add Sean-mn/ssak-ssak
codex plugin add ssak-ssak@ssak-ssak
```

Update with `codex plugin marketplace upgrade`.

## Antigravity

```bash
git clone https://github.com/Sean-mn/ssak-ssak.git
agy plugin install ./ssak-ssak
```

To update, run these commands from the directory containing the clone.

```bash
git -C ssak-ssak pull
agy plugin install ./ssak-ssak
```
