# Release templates

## Plan for the user

```text
Proposed version: <current> → <next> (<reason>)
Release base: <ref> at <sha>
Release branch: <branch>
Files: <exact paths, version fields and planned changes>
Validation: <commands>
Commit subject: <subject>
Draft PR: <off | requested, with separate approval after the commit>

<grouped release notes>

Approve this local release plan?
```

## Grouped release notes

Use the repo's release notes format if it has one. Otherwise use the groups below
and omit empty groups. Describe each user-visible change once. Include migration
steps for breaking changes when the repository documents them.

```markdown
### Breaking changes
- <change and migration>

### Features
- <feature>

### Fixes
- <fix>

### Other
- <other change>
```

## Draft PR

Use the repo's PR title and body format first. Otherwise use `chore: release <version>`
and this body. Show the exact title and body before asking to push the release branch
and open the draft PR. Include the convention result, commit count, rule sources and full approved head in the preview.

```markdown
## Summary
- Prepare release <version>.

## Release notes
<grouped notes>

## Testing
- <command and result>
```
