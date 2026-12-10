## Context

Axonn's `run-the-main-prepush-on-the-loop-seats` (design D1 to D3) decides
the route; this change builds its gatehouse half.

## D1. The verdict is a blob under a ref named for the tree

The run writes its verdict as JSON with `git hash-object -w` and pushes it
as `+BLOB:refs/verdicts/prepush/<tree>`. A rerun on the same tree replaces
it. The lookup fetches that one ref into the same local ref and reads the
blob. The blob holds every step's result, red ones included, because
`_build/prepush.passed` keeps passes only and a refusal must name the red
step. Only a red, a block, the environment or a `skipped` step counts as
not passed; `unaffected` is a step skipped by its scope.

## D2. The shared store is merged, never written

`merge_shared/2` lists the shared store (a directory, or `ssh HOST ls -1
PATH` with `BatchMode` and a five-second connect timeout) and records each
key the local store lacks. Keys are file names, so a pass is taken only
under the exact closure key; a name outside `[A-Za-z0-9_.-]` is ignored.
Seats already share one store through `GATEHOUSE_PASS_STORE`
(`deployment/FR-410`).

## D3. Unrelated reds by the closure the selector computes

"Reached" is the test `Gatehouse.Tests.Nightly` already uses: a changed
path between the base and the working tree lies in the file's closure. One
record per file and tree sits beside the pass store (`unrelated-reds`), one
quarantine record per file (`quarantined`), holding the two trees, their
messages and the tracked item `unrelated-red/<file>`. A lane whose every red
file is quarantined counts as passed with a warning; a reached red fails
whatever the history. Removing the quarantine record closes the item.

## Forward review

### Related changes

- Axonn `run-the-main-prepush-on-the-loop-seats`: takes these on its pin.
- `keep-checks-moving-on-a-busy-loop-host`: the seats this verdict comes from.

### Options

Two-way door: the flag, the knob and the record directories can be dropped
without a migration.

### Load and time budget

One `git push` per published run, one `git fetch` per lookup, one listing
per selection.

### Complexity

One new module per part; one status clause in the lane runner.

### Resource bounds

The shared listing is one line per key; the records are one small file per
red file and tree.

### Recursion and re-entry

None.

### Failure and degraded mode

A failed publish prints a line and leaves the run's verdict as it was; an
unreachable shared store degrades to the local one; a lookup that cannot
fetch reads no verdict.

### Observability

Each published run prints one `verdict ... published` or `not published`
line; each selection prints one `shared passes` line; `mix gatehouse.quarantine`
lists every quarantined file with its item and trees.

### Second and third step

Axonn tasks 2.x wire `--publish` into the seats and the verdict lookup into
`.githooks/pre-push`; a later step may let the seats write the shared store
directly.

### Security and tenancy

A forged verdict ref admits an unchecked push; the mirror restricts
`refs/verdicts/*` to the loop account (Axonn task 2.2).

### Public interface

`mix gatehouse.run prepush --publish REMOTE`, `Gatehouse.Verdict`,
`Gatehouse.Tests.Store.merge_shared/2`, knobs `GATEHOUSE_SEAT` and
`GATEHOUSE_SHARED_PASSES`.
