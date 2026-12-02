# Local project wiki

Run `scripts/wiki` with Python 3.8+ and its standard sqlite3 module. In the examples `wiki` means `python3 "<installed skill directory>/scripts/wiki"` (on Windows use `python`). On Unix you can also put the script directory on PATH. Reads open SQLite in read-only mode. There is no repository scan, server or setup command. The first put or alias write creates the database.

All worktrees share `ssak-ssak/wiki.sqlite` under `LOCALAPPDATA` on Windows or `XDG_DATA_HOME` (default `~/.local/share`) elsewhere. To choose another location set `SSAK_WIKI_DB` to an absolute path outside the repositories.

If an agent needs an always-loaded instruction, use this one line:

> When project ownership, design rationale or change impact affects the task, use wiki lookup <project, event or alias> --on <overview|decision|change> and check the relevant evidence paths.

## Example

Suppose a billing consumer interprets the order amount in minor units. After verifying that contract on the base branch, register the relationship and an event alias:

```sh
wiki put orders/billing/amount \
  --when event:orders/order.created change:amount_minor \
  --when project:billing overview \
  --fact "Billing reads amount_minor as integer minor units." \
  --path billing/src/consumers/order_created.py \
  --path billing/tests/contracts/test_order_created.py
wiki aliases event:orders/order.created 주문생성
wiki lookup 주문생성 --on change
```

Stdout:

```json
[{"fact":"Billing reads amount_minor as integer minor units.","paths":["billing/src/consumers/order_created.py","billing/tests/contracts/test_order_created.py"]}]
```

## Lookup and pagination

For repeated reads, launch `wiki session` once on the first lookup. Keep the child process's stdin and stdout open. Send one UTF-8 JSON object per line, flush it, then read one reply line. For example, send:

```json
{"name":"주문생성","on":"change","field":"amount_minor"}
```

The reply has a `facts` array containing the same rows as `lookup`. A partial page also has a `page` object with `next_after` and `remaining`. Pass `next_after` as the next request's `after` with the same name, action and field. A failed request returns one `{"error":"..."}` reply and the session accepts another request. Close stdin or send an empty line to exit. Each request opens a fresh read-only snapshot, so later requests see committed changes and idle sessions hold no database lock.

In a shell without a reusable process handle, a pipeline can send several known requests to the same interpreter:

```sh
printf '%s\n' '{"name":"주문생성","on":"change"}' '{"name":"billing","on":"overview"}' | wiki session
```

- Use `lookup NAME --on overview|decision|change [--field FIELD] [--after ID]`. A field lookup returns its field-specific and whole-event rules. Omitting the field returns every matching rule for that action. Each fact appears once.
- Names match exactly after case folding, Unicode NFC normalization and whitespace normalization. Punctuation is significant. Qualified IDs (`project:billing`, `event:orders/order.created`) select a subject directly. Use them when short names or aliases collide.
- Each stdout JSON array contains at most six whole facts and 2,400 Unicode characters of JSON (excluding the line ending). If more match, stderr carries e.g. `{"next_after":12,"remaining":3}`. Repeat the same lookup with `--after 12`. A final page has no cursor. Each call reads a consistent snapshot. Restart a multi-page lookup if the wiki changes during the analysis.
- A missing database or unknown name returns `[]` without creating anything. Errors, including ambiguity, exit 2 and go to stderr.

## Maintenance

- `put KEY --fact TEXT --path PROJECT/FILE --when SUBJECT CONDITION` accepts repeated paths and conditions. Conditions are `overview`, `decision`, `change` or `change:FIELD`. Use `decision` for a design choice and its reason and `change` for dependencies or change precautions. One transaction replaces the body, paths and all rules for that key. Split oversized records before saving. Use keys naming the relationship (such as `orders/billing/amount`) so field renames can update it in place.
- `aliases SUBJECT [ALIAS ...]` replaces that subject's alias list. Its canonical ID and short name continue to work. An empty list clears the aliases. Use one qualified ID per project or event across all repositories.
- `remove KEY` retires the fact and its lookup rules in one transaction. Other facts for the same event remain available.
