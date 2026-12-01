# SCR-001: D2, D3 and D4 name a weekly allowance, a ledger ratio and a plan row store that the code does not have

Status: accepted

Recommended: take the window size and the sonnet ratio from operator settings and keep a deferred launch as a setting row until the weekly budget change lands; behaviour NO for every scenario of this change.

Covers: openspec/changes/launch-within-the-account-window/design.md#D2, #D3, #D4

## Trigger

Signature: not doable as written
Criterion: tasks 1.1 and 2.1
Iterations affected: 2 (lane launchwin-1201, first hand-back and review fixes)
Cost to date on this criterion: $0.00

## Current text

> D2: "with the window size a per-account setting (default from the calibrated weekly allowance divided by the weekly window count, `coding-loop/FR-061`)."
> D3: "A deferred launch is a plan row with state `deferred` and the reset time."
> D4: "sonnet's cost (the cost scaled by the model's price ratio from the weekly ledger of `coding-loop/FR-060`)"

## Why the loop cannot satisfy it

`coding-loop/FR-060` and `FR-061` exist only in the approved, unimplemented change `pace-the-loop-to-a-weekly-budget-and-tune-it-live`: there is no calibrated weekly allowance and no weekly ledger in `packages/lagrange_loop/lib`. `Lagrange.Loop.Plan` prints a dry run and keeps no rows, so there is no plan row to put in a `deferred` state.

## Fault layer

Design

## Proposed replacement

> D2: the window size is the per-account setting `launch.window_size:ACCOUNT`, in the `weighted` tokens of the `turn` record. With no setting the window is unknown and the launch starts as before (`coding-loop/FR-1876/S2`), and `limits` says so. When `pace-the-loop-to-a-weekly-budget-and-tune-it-live` lands, its allowance becomes the default.
> D3: a deferred launch is the setting row `launch.deferred:ACCOUNT:RESET:ID` with its reason. The runner records `launch_deferred`, waits for the reset as it waits on a limit hold, and asks again; another account may start it first.
> D4: the price ratio is the setting `launch.sonnet_ratio`; with none, no task is moved to sonnet and a launch that does not fit is deferred.

## Behavior change?

NO: every scenario of FR-1876, FR-1877 and FR-1878 holds as written; only the sources of two numbers and the store of a deferral change.

## Blast radius

local
Capabilities affected: coding-loop (launch gate only)

## Downstream regeneration required

- [x] none of specs/, tasks.md, contract.yaml
- [ ] `pace-the-loop-to-a-weekly-budget-and-tune-it-live` supplies the default window size and ratio when it lands

## Alternatives considered

- Implement the weekly allowance and ledger here. Rejected: they are the scope of `pace-the-loop-to-a-weekly-budget-and-tune-it-live`.
- Hold this change until that one lands. Rejected: the gate, the alert and the model switch are useful now with operator settings, and an unset gate changes nothing.

## Decision

By: person (standing permission 13, orchestrator review of lane launchwin-1201)
Date: 2026-12-01
Rationale: the scenarios hold, an unset window keeps today's behaviour, and the missing sources belong to the weekly budget change.
