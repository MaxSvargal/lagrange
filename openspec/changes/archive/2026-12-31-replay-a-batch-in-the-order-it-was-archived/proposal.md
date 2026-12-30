## Why

The `readonly` step replays the archives of a diff to prove that they, and nobody else, wrote the living specs (`verification/FR-9155`, `verification/FR-9202`). On 304e047cf3, which archives 359 open changes at once, it reported all 27 files of `openspec/specs/` (the design's `## Evidence`), for two reasons:

- It archives in the order of the change names. 7 of the 359 modify or remove a requirement that a later-named change adds, so the replay stopped at the first of them and explained nothing.
- For a commit it counts every change with a deleted file as archived: 364 changes in that commit, of which 359 left `openspec/changes/`.

## What Changes

- **`verification/FR-10637`: a batch is replayed in the order that wrote its specs**, read from the deltas and from the specs the diff holds.
- **`verification/FR-9202`: a commit archives a change when it moves its directory into the archive**, not when it deletes a file in it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: verification/FR-10637 (added), verification/FR-9202 (modified).

## Non-Goals

- Accepting a spec that no archive order produces: the comparison stays byte for byte.
- Accepting a change created and archived in one commit: nobody could review it while it was open.
- Fewer `openspec` processes per replay, or one replay where a diff now takes two.

## Metric

- Specs of 304e047cf3 reported although an archive wrote them: 25 of 27 before; target 0.

## Impact

- `gatehouse_openspec`: `lib/gatehouse/open_spec/archive_move.ex`, and the new internal `archive_order.ex`.
