# Impact report

## Blast Radius Matrix

**Scope** — <target paths or symbols and proposed change, or the base and HEAD commit IDs>

| Classification | Surface | Dependent evidence | Impact |
| --- | --- | --- | --- |
| Certain | <surface and path:line> | <dependent path:line> | <direct effect or the condition that would cause it> |
| Likely | <surface and path:line> | <dependent path:line> | <indirect effect and the links in the chain> |
| Unlikely | <surface and path:line> | <candidate path:line> | <why the candidate is unaffected> |

Use one row per surface and dependent location. Order rows by classification, then by surface and dependent path. Cite the dependent line that demonstrates the relationship. For a removed surface, label its citation as a merge-base line. Report when no dependents were found. List any limits on coverage, including consumers or runtime wiring you could not verify.

## Targeted checks

| Command | Covers | Result |
| --- | --- | --- |
| `<test or typecheck command>` | <Certain or Likely dependent path:line and behavior checked> | <Recommended, Pass (exit 0), Fail (exit status and first relevant error), or Skipped (reason)> |

Group shared commands into one row and cite each dependent covered. Report any Certain or Likely dependent with no available targeted command.
