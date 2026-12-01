# Clarification templates

Replace placeholders with the agreed details. Write “None” where a section has no applicable entries.

## Spec

```markdown
# Spec: <short title>

## Problem
<Current behavior, who is affected, and the intended outcome. Link the source issue when there is one.>

## Acceptance Criteria
- [ ] AC1. <Given a relevant condition, state the observable behavior.>
- [ ] AC2. <State the expected behavior for a relevant edge case or failure.>

## Non-goals
- <Name the related change or behavior outside the agreed scope.>

## Affected Areas
- <File, symbol or user-facing surface and why it is involved.>

## User Decisions
- <Decision and chosen option. Say when the user delegated the choice.>

## Verification Plan
- AC1: <Repo check or manual steps and expected result.>
- AC2: <Boundary or failure check and expected result.>
- <Applicable platform, version or compatibility constraints.>
```

For a provisional spec, mark it “Provisional” and add an “Open Decisions” section.
List each unresolved decision and what it blocks.

## GitHub issue draft

Give the title separately from the pasteable body. For an issue form, give the
answers in field order using the form's labels. Keep the spec's acceptance
criteria and verification plan in the matching fields or in the body.

Use the spec sections as the body when no repository template applies. Omit the
spec's top-level heading because the issue title already appears separately.
