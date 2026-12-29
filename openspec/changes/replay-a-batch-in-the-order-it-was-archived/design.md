## Context

`Gatehouse.OpenSpec.ArchiveMove` copies the base's OpenSpec tree, archives the diff's changes in it with `openspec archive` and passes the read-only paths that come out equal. The order of the archives is not recorded: every directory of a batch carries the same date.

## Evidence

`MEASURED 2026-12-29`, on 304e047cf3 against its parent:

- In name order 7 of 359 archives fail. Tried again after the others they succeed, and 18 specs still differ: 17 hold the same requirements in another order, and `hosting` differs in the text of 7. So a retry is not enough.
- In the order of this change all 359 succeed at the first try and 25 of the 27 files under `openspec/specs/` are equal byte for byte; none was explained before.
- The other two are right to be reported. `hosting` was written by a change created and archived in that commit. `testing` holds three requirements of the parent between two groups the batch appended, which no archive does; a merge put them there.
- One spec line changed beside the same batch is reported.

## Decisions

- **D1. The order is derived, then proven.** `openspec archive` refuses a delta whose requirement is missing, appends ADDED requirements in archive order and keeps the last MODIFIED text, so the deltas and the final specs give the order. The replay compares bytes as before, so a wrong order can only report a path and never pass one.
- **D2. Not a retry of the failed archives.** It ends the first fault and leaves the 18 specs unequal.
- **D3. Not a recorded order.** A file naming the order would have to be written by each archive and would say nothing about the batches already made.
- **D4. One comparison of two trees names the archived changes**, for the working tree and for a commit: open in the first, gone in the second, and a new dated directory in its archive.

## Risks / Trade-offs

- [A title removed by one change and added again by another gives edges both ways] -> the walk cuts the cycle and the replay judges the result; at worst the spec is reported, as today.

## Forward review

### Related changes

- `replay-an-archive-batch-in-one-pass` (archived): one index and lock write for each replay, and a progress line for each archive.
- `archive-finished-changes-by-themselves` (draft): larger batches, which this change lets pass.

### Options

Two-way door: one internal module and one function. The other ways are D2 and D3.

### Load and time budget

Deriving the order of 359 changes takes 0.8 s; the replay takes 68 s on the Mac at load 14 to 24.

### Complexity

One pure module of about 150 lines; the name-order replay and the scan for deleted files go.

### Resource bounds

None new: the same temporary tree, removed at the end.

### Recursion and re-entry

The walk marks a change before it visits what comes earlier, so a cycle ends.

### Failure and degraded mode

An archive that fails, or an order that is wrong, leaves the path a finding.

### Security and tenancy

No read-only path passes that a replay does not reproduce.

### Public interface

None: `Gatehouse.OpenSpec.ArchiveOrder` is internal.

### Observability

The progress lines name the archives in the order they are replayed.

### Second and third step

A diff with a spec no archive explains is replayed twice, once over the fork and once over the commit's parent. The second replay can be skipped when both are the same tree.
