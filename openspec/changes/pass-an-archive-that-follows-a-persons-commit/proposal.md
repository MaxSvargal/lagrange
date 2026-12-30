## Why

`refuse-a-landing-that-edits-protected-paths` makes the `readonly` guard block at a landing. Before that, the guard must pass every edit a person or the platform's own tool made, and one ordinary landing fails today: an approval followed by the archive of the same change.

The guard passes a path when a person made every commit of the range that changed it (`packages/gatehouse/lib/gatehouse/ceilings.ex:78`), or when exactly one commit changed it and that commit is an archive replayed exactly (`packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_move.ex:64`). A contract that a person's approval changed and an archive then moved has two commits, each allowed, and is refused. Two archives of one range that write the same living spec are refused for the same reason.

## What Changes

- **`verification/FR-12277`**: the guard judges a path commit by commit. A path passes when each commit that changed it is a person's commit or an exact archive.

## Non-Goals

- What counts as a person's commit (`verification/FR-9121`) or as an exact archive (`verification/FR-9202`).
- The time a replay takes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: ADDED `verification/FR-12277`.

## Impact

- `gatehouse`, `packages/gatehouse/lib/gatehouse/ceilings.ex`: the person's commits of one path.
- `gatehouse_openspec`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_move.ex`: the judgement of each commit.

## Consumers

- Whoever lands a change approved and archived in one range, in the platform or a product.
  Cost: one replay for each archive commit of the range.
  Escape hatch: land the approval and the archive one after the other.

## Evidence

- MEASURED 2026-12-30 on `5b65663932..bad8e58d22`, a real landing: as `agent` the guard refused `openspec/changes/land-every-lane-through-one-queue/contract.yaml`, which `883880178b` (a person's approval) changed and `021214dfec` (the archive) moved. No other path was refused.

## Metric

| Item | Baseline (2026-12-30) | Target |
|---|---|---|
| Paths the guard refuses in `5b65663932..bad8e58d22` | 1 | 0 |
