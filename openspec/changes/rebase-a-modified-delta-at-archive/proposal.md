## Why

A MODIFIED block in a change's delta is a full copy of a living
requirement with edits. `openspec archive` replaces the living block with
it (`packages/lagrange_loop/lib/lagrange/loop/finish.ex:64`). When
another change archived first and edited the same requirement, the later
archive silently writes back the old text around its own edit, undoing
the first. Several open changes modify `coding-loop/FR-246` and
`coding-loop/FR-351`; on the 2026-11-20 and 2026-11-21 trains a person
rebased such deltas by hand before each archive. Overlap is detected
(`verification/FR-1137` of `give-each-capability-an-owner`), but its
non-goal leaves the merge to a person.

## What Changes

- **Rebase each MODIFIED block by a 3-way merge before the archive
  (`verification/FR-1384`).** `mix gatehouse.openspec.rebase_deltas
  CHANGE` takes, per MODIFIED requirement: base, the living text at the
  commit that last wrote the delta file; theirs, the living text now;
  ours, the delta's text. A clean merge rewrites the delta block; equal
  base and theirs leave it unchanged. A conflict, or a requirement the
  living spec no longer has or renamed, refuses with the id and the
  conflicting lines. The loop's archive and the lander's archive run it
  first.

## Non-Goals

- Merging ADDED or REMOVED blocks: an ADDED id cannot collide (ids are
  reserved), a REMOVED one only checks presence.
- Detecting overlaps between open changes (`verification/FR-1137`).
- Merging a conflict automatically: a conflict stays a person's or the
  author agent's.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: `verification/FR-1384` (added).

## Impact

- `packages/gatehouse_openspec/lib/`: the rebase task over the delta parser.
- `packages/lagrange_loop/lib/lagrange/loop/finish.ex`: `archive/3` runs it before `openspec archive`.
- Lander archive scripts: call it the same way.

## Metric

`hand_rebases_per_train`, lower: commits in a train that edit only a
MODIFIED block of an open change's delta right before its archive.
Falsified if the next three trains still hold one.
