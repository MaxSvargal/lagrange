## Why

On 2026-12-12 at 04:00Z the RESHER loop on 178 ticked "started [], planning [],
waiting 198" and warned "the loop is idle with work since 2026-12-12T03:09:25Z:
198 changes wait", naming no reason. Meanwhile the host ran at load 30 of 64
with free accounts. The waits read "waiting on the path lock of lib held by
loop ... for change 20-add-cash-and-income-expense-ledgers". The owner's goal:
the loops never stall and run on their own.

The watch keeps its own claim on a change whose newest loop was stopped
(`coding-loop/FR-395/S2`), and that claim keeps the locks it was taken with
(`packages/lagrange_loop/lib/lagrange/loop/claims.ex:117`, `refresh/4`). No loop
runs the change, and the holder is the live watch itself, so the claim never
lapses `gone`. Its `path:lib` lock then holds every change under `lib/`
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1578`, `overlapping/2`)
until a person runs `release --force`. The idle warning
(`packages/lagrange_loop/lib/lagrange/loop/health.ex:67`) gives only a count, so
the journal never showed the cause.

## What Changes

- **`coding-loop/FR-10008`: a kept claim with no live loop is refreshed without
  its locks.** The stopped change still waits on its claim, and the other changes
  start.
- **`coding-loop/FR-10009`: the stall warning lists the reasons the changes
  wait.** The 10 most frequent come first, each with its count and first changes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-10008 and coding-loop/FR-10009 (added).

## Non-Goals

- Releasing the kept claim itself: `coding-loop/FR-395/S2` and
  `coding-loop/FR-397` keep the stopped change off until a person releases it.
- Changing the tick line or the `stall` item, which already lists each change
  with its reason.

## Metric

- Changes held only by a stopped loop's lock: 198 at 04:00Z, target 0.
- Stall warnings that name no reason: every one now, target none.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`, `packages/lagrange_loop/lib/lagrange/loop/claims.ex`, `packages/lagrange_loop/lib/lagrange/loop/health.ex`.
- `packages/lagrange_loop/test/release_a_stopped_loops_locks_and_group_the_stall_reasons_test.exs`: the tests of release-a-stopped-loops-locks-and-group-the-stall-reasons.
