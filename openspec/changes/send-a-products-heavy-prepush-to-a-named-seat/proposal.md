## Why

A product author on a busy workstation runs `mix prepush` and the machine
runs out of memory, while the loop host that could take the run sits idle.
To reach that host at all, the author types its address into the product's
committed gate config. This change is a follow-up to
`admit-every-gate-run-through-one-seat` (approved, 0 of 8), which replaces
`Gatehouse.GateSlot` later; it delivers the two gaps now and names how that
change keeps them.

Read on 2026-11-21:

- `Gatehouse.GateSlot.alias/2` offloads only `"gatehouse.run precommit"`
  with no arguments (`packages/gatehouse/priv/mix/gate_slot.exs:53`,
  `@offloaded`). A `heavy: true` alias such as `prepush` always holds a
  local slot and runs on the workstation.
- On the owner's Mac (14 CPUs, a 9.7 GiB Docker VM), the heavy prepush is
  the run that OOM-killed test Postgres and the capture recorder while
  lanes ran. `lagrange-lane-gate REPO prepush` already runs a routed
  prepush on the loop host (`deployment/FR-422`).
- The heavy queue's router already treats the loop host as a seat and
  passes over one over its load ceiling (`testing/FR-1347`, `FR-1348`,
  `packages/gatehouse/lib/gatehouse/heavy_run/route.ex`), and already reads
  the user's seats file (`testing/FR-1444`) and the host's
  (`testing/FR-1437`). The product alias never enters that queue.
- `GateSlot.Offload.plan/1` reads only `.gatehouse.exs` `handback: [host:,
  repo:, remote:]` (`gate_slot.exs:815-835`). So Axonn committed the loop
  host's address in `axonn@3c750c545:.gatehouse.exs:6-10` (Axonn main 3c750c545).
- The `GateSlot` moduledoc tells a product to require
  `deps/gatehouse/priv/mix/gate_slot.exs` (`gate_slot.exs:6`). In a product
  the file is at `deps/lagrange/packages/gatehouse/priv/mix/gate_slot.exs`,
  or under `LAGRANGE_PATH`, as Axonn's `axonn@3c750c545:mix.exs:1-9` builds it by hand.

## What Changes

- **A heavy product gate goes through the heavy queue**
  (`gates/FR-069`). A `heavy: true` alias with no arguments of its own
  enqueues its run and follows it by id, so the router places it: on the
  workstation's own seat, or on a named seat when the workstation's load
  is over its ceiling, or when the seat would finish it first while the
  local heavy slot is held. The run's log streams back as it is written,
  and the alias exits with the run's status. With no seat answering, the
  run stays local and its route line names the seat passed over
  (`gates/FR-060/S3`).
- **A product names a seat, never an address** (`gates/FR-068`). The
  precommit offload and the hand-back read the same seats the heavy router
  reads: the seats file of the machine (`testing/FR-1437`, `FR-1444`,
  filled from the fleet file by `deployment/FR-480`), selected by
  `handback: [seat: NAME]` or by `repo:` alone. A host address in
  `.gatehouse.exs` still works and is reported once per run with the line
  to write instead.
- **The moduledoc path is fixed** to the path a product has.
- **The overload rerun streams any bytes** (`testing/FR-1349`).
  `Gatehouse.Gates.rerun_in/2` writes its rerun's output as bytes, so a
  line that is not whole UTF-8 is shown instead of killing the gate with
  `ArgumentError` and then `:epipe` (design D5).

## Non-Goals

- The seat archive, the door, the memory dimension and the one queue of
  `admit-every-gate-run-through-one-seat`: when it lands, its
  `gates/FR-059` and `gates/FR-060` take over these two behaviours, and its
  targets name a seat as this change does.
- Changing the router's scoring (`testing/FR-1347`).
- Memory-aware admission: `gates/FR-056`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: adds `gates/FR-068` and `gates/FR-069` beside `gates/FR-056` to
  `gates/FR-060`.

## Impact

- `gatehouse`: `priv/mix/gate_slot.exs` (`alias/2`, `Offload.plan/1`,
  moduledoc), `Gatehouse.Handback`'s seat lookup, `Gatehouse.Gates.rerun_in/2`.
- Axonn: `axonn@3c750c545:.gatehouse.exs:6-10` loses the address; the owner's
  `~/.config/lagrange/heavy-seats.exs` names the loop host.

## Consumers

- Axonn, through `axonn@3c750c545:mix.exs:189-195` (`Gatehouse.GateSlot.alias("gatehouse.run
  prepush", heavy: true)`) and `axonn@3c750c545:.gatehouse.exs:6-10`.
  Cost: one seats-file row on the workstation; three lines deleted.
  Escape hatch: `GATEHOUSE_LOCAL_ONLY=1` keeps a run on the workstation, as
  today.
- Reelsberry, through the same alias once it takes `GateSlot`.
  Cost: the same row.
  Escape hatch: the same variable.

## Assumptions

- "Held" means every local heavy slot of the account is held, as
  `GateSlot` counts them today.
