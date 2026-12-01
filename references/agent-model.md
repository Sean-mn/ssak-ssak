# Agent model

Shared by skills that start subagents, Herdr panes, or headless workers. Use these tier names when referring to model selection.

## Claude model tiers

| Tier | Model | Subagent alias | Herdr fallback ID |
| --- | --- | --- | --- |
| Primary fallback | Opus 5.5 | `opus` | `claude-opus-5-5` |
| Fast | Sonnet 5.5 | `sonnet` | |

## Primary model

1. Every agent file says `model: inherit`. The primary model defaults to the session model. Omit the model option when using the session model. For a named tier, pass the subagent alias from the table.
2. When the session model ranks above Opus (for example, Fable or Mythos), ask once before starting the first agent that uses the primary model. Follow [asking-the-user.md](asking-the-user.md). Offer the primary fallback (recommended) and the session model. Use the primary fallback when the user accepts the recommendation or the harness has no way to ask. Use the same choice for primary-model work throughout the run.
3. Use a model explicitly supplied in the command as given, for example with `--herdr <model>` or `/ssak-orchestrate <model>`.
4. When the subagent tool has no model option, use the session model and skip the model question. Mention this in one line if the session model ranks above Opus.
5. Herdr panes require `--model`. Pass the full model ID of the selected model unless the user supplied a model in the command.

## Match the model to the task

- Use the primary model for code writing (`ssak-worker`) and judgment (`ssak-reviewer`, `ssak-refuter`, and first-pass `ssak-verifier`). Use `effort` as the main control for depth.
- Use the fast tier for `ssak-scout`. Its work is limited to locating code and the worker checks its map.
- When the user asks for fast or low-cost mode, the fast tier can also handle mechanical work such as extracting log lines or running lightweight, non-runtime checks with explicit criteria. Keep interpretation of results and verification verdicts on the primary model.
- If the harness lacks the fast tier or the subagent tool has no model option, use the session model for those tasks.
