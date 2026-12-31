# Close the notices of closed asks

## Why

On 2026-12-31 the loop's inbox held 60 open notices that an ask of a usage limit was closed with its run, and 16 that an ask over a conflict with the moved base was. `coding-loop/FR-12431` closes an item whose condition is over, but its rule left out the notice that `Lagrange.Loop.Invariants.asks/3` opens an hour after a run ended: the notice stayed until the 48 hours of `coding-loop/FR-10303`, also when the limit had reset or the change had run again or landed.

## What Changes

- The same update closes a notice of a closed ask once its change moved on after the ask was raised, or is archived, or the limit it names has reset.

## Non-Goals

- No second pass: `Lagrange.Loop.Inbox.clear/2` keeps the one rule.
- Notices of other causes (a stopped sign-in, an egress fault, a preflight) keep their own ends.
- A notice whose change did not move on stays: it still says that nobody took the answer.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: MODIFIED `coding-loop/FR-12431` with `S4`.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/inbox.ex`, `packages/lagrange_loop/lib/lagrange/loop/invariants.ex`. The first tick after the deploy closes the backlog.

## Metric

| Item | Baseline (2026-12-31) | Target | Where read |
|---|---|---|---|
| Open notices of closed asks whose cause is gone | up to 76 | 0 | `mix lagrange.loop inbox` on the loop host |
