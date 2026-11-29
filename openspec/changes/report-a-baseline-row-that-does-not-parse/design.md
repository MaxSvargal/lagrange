## Evidence

- `lagrange@8a540ed16:packages/gatehouse/lib/gatehouse/bookkeeping.ex:10` (annotation pattern), `:236-238` (key and values of a keyed row).
- `lagrange@8a540ed16:packages/gatehouse/lib/gatehouse/memory.ex:20-25`, `:93-102`.
- `lagrange@8a540ed16:packages/gatehouse/lib/gatehouse/dead_paths.ex:75-85`.
- Commits `b95fb3eac` and `fc93b5d25` (the row with a free comment, then without).

## Decisions

- Report in `dead_paths` beside `stale_memory/2`: the check already reads the file, carries `file` and `line`, and runs in every precommit, so no new step is added.
- A row is malformed when `Bookkeeping.numbered/2` gives it a key and its values are not one integer; the finding quotes the values so the stray comment is visible.
- A step with no row is named, not failed: a new step has no row until `mix gatehouse.memory --write` records one, so a red would block every new step; the name in the summary is the fix for silence.
