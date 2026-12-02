# ssak-pr templates

Fill in every placeholder. Use the repo's language for PR titles and bodies.
Use the user's language for the preview and result.

## Fallback PR body

Omit the issue reference, dependency or risk section when it does not apply.

```markdown
## Summary

<what changes and why>

<verified issue reference>
<for a stacked PR, what this PR depends on>

## Changes

- <change in this PR's commit range>

## Testing

- <command, result and scope>
- <checks reused from this session and checks not rerun, with reasons>

## Reversibility / Risk

<migration, schema, public API or config impact and how to roll back>
```

## Draft preview

Show one block per PR, from the bottom of the stack to the top.

````markdown
### Draft PR <position>

**Title**: <title>
**Branches**: <base> ← <head> (<owner/repo>, approved head <full SHA>)
**Conventions**: <branch and outgoing commit checks, count and rule sources>

**Body**

```markdown
<complete PR body>
```

**Commits**

```text
<one hash and subject per line>
```
````

## Result

```markdown
| Base ← head | Draft PR |
| --- | --- |
| <base> ← <head> | <URL> |
```

If a stack stops partway, list the PRs opened so far, the branch where it stopped
and why. Identify any branch pushed without a confirmed PR.
