## Why

The owner's hardening pause (2026-11-07) lets loops take only chosen
hardening changes. `Lagrange.Loop.Watch.decide/2` starts every approved,
planned change whose dependencies are archived, in order of `priority:`
and id (`coding-loop/FR-016`). On the server dozens are startable,
feature work among them. The only brake is `mix lagrange.loop pause`,
which holds every start, the chosen ones too.

## What Changes

- **A hold that admits only prioritized changes (`coding-loop/FR-233`).**
  `mix lagrange.loop pause --unprioritized [--by orchestrator] [--reason
  TEXT]` places the hold `unprioritized` and `resume --unprioritized`
  lifts it, stored as the `staging` hold is (`Lagrange.Loop.Store.Hold`).
  While it holds, the watch skips a change with no `priority:` and lists
  it as waiting with a reason that names the hold and how to lift it.
  Changes with a priority start as before, within `limits`.
- `status` lists the active holds; the waiting reasons reach the inbox
  through the existing wait items.
- `mix lagrange.loop run CHANGE` ignores the hold and says so in the spec.

## Non-Goals

- Choosing which changes get a priority. A person or the orchestrator sets
  it (`coding-loop/FR-055`).
- A count-based hold or a share of lanes (`limit-open-changes-and-reserve-a-hardening-share`).
- Holding follow-up or staging work. The `staging` hold is separate.

## Risks and decided questions

- Risk: a priority set for ordering now also admits the change. The hold
  is the owner's tool for exactly that; its reason says so.
- Q1. Plan runs under the hold. Decided in design D2.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-233`.

## Impact

- `packages/lagrange_loop`: new `Lagrange.Loop.PriorityHold`; `Watch`
  reads it into the start rule's context; `mix lagrange.loop` gains
  `--unprioritized`; `Status` prints the holds.
- RESHER, Axonn and Reelsberry run the same watch. With no hold set,
  nothing changes.
