# Project wiki experiment — on hold

The prototype and its optional `/ssak-impact` integration are preserved on
`feat/local-project-wiki`. Keep using direct repository search for impact
analysis. The local trial found the same evidence with `rg` alone, and keeping
wiki records current would add work.

## What we measured

On Windows at commit `d378704`, workers answered eight different questions in
the ssak-ssak repository. Four concerned GitHub Actions workflows and four asked
which skills referenced a shared script. Each worker knew the search term and
the relevant directory. The wiki already contained the matching records.
Both approaches checked the source and returned the same lines in 12 files.

| Workers sharing the eight tasks | Direct search | Wiki, including session startup | Wiki, session already open per worker |
| --- | ---: | ---: | ---: |
| 1 | 230 ms | 310 ms | 157 ms |
| 4 | 89 ms | 233 ms | 57 ms |
| 8 | 71 ms | 293 ms | 48 ms |

Times are medians across 12 runs for the whole batch. With eight workers,
reusing sessions saved 23 ms. Starting sessions for that batch cost 222 ms
more than direct search. Direct search returned 8,954 characters of tool
output. Wiki lookup plus source verification returned 11,135. The timings
exclude model reasoning and the cost of writing and maintaining wiki records.

## When to revisit

Revisit this branch if a real change misses a consumer in another repository,
or if agents repeatedly have to rediscover a design decision that changes
which files they edit. Replay that task with direct search and with a wiki
entry. Check whether the entry uncovers evidence the agent would otherwise
miss, and account for who updates it when the dependency or decision changes.

The [CLI usage and storage format](references/usage.md) describe how to resume
the experiment.
