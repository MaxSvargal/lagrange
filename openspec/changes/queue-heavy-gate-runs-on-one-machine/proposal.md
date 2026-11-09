## Why

On 2026-11-10 nine lanes ran at once on the owner's Mac (14 schedulers,
36 GiB), each running `mix precommit`, `mix test` and `mix lagrange.land`
when it liked: 24 BEAM VMs, 75 mix processes, about 10 GB resident, single
files taking over 10 s to compile, one `mix lagrange.land` taking hours,
and one VM growing to 41 GB until the owner killed it.

`Gatehouse.Budget` (`testing/FR-901`) sizes the parallelism inside one gate
run and keeps a memory reserve, and `Gatehouse.HeavyRun` (`testing/FR-935`)
lets `GATEHOUSE_HEAVY_RUNS` heavy runs hold the machine at a time. Nothing
bounds how many gate runs start on one machine: a light run takes no seat,
and every run, light or heavy, compiles its dependencies before it reaches
any lock, because Mix compiles stale dependencies before it can load a
task one of them defines.

## What Changes

- **A gate command takes a gate slot before Mix compiles.**
  `packages/gatehouse/priv/mix/gate_slot.exs` defines
  `Gatehouse.GateSlot`, which a project's `mix.exs` loads before its
  dependencies compile, as it loads `Gatehouse.StepAlias`.
  `Gatehouse.GateSlot.alias/2` wraps a command; the alias holds a
  loopback port from a machine-wide pool while the command runs, so the
  kernel frees it when the command dies.
- **The pool size comes from the machine.** `GATEHOUSE_GATE_SLOTS` when it
  is a positive integer, else the larger of 1 and the smaller of the
  schedulers over 4 and the free GiB over 6.
- **A waiter says for whom it waits.** One line with each holder's label,
  pid and directory; no timeout.
- **Nested commands reuse the slot.** A holder exports
  `GATEHOUSE_GATE_SLOT`; a child that finds it naming a live slot, or that
  runs inside a heavy run, takes none.
- **Heavy commands leave one slot.** A heavy command takes only the
  pool's first slots, all but one when there are two or more, so a
  prepush waiting for the heavy-run seat never blocks every precommit.
- **The root `mix.exs` wraps its gate commands**: `precommit`,
  `test.affected`, the lane sets and `openspec.check` as light;
  `prepush`, `test.lanes` and `gatehouse.handback` as heavy.
  `mix lagrange.land` reaches slots through the `mix precommit` and
  `mix openspec.check` it starts.

## Non-Goals

- A new gate step. This schedules existing runs; the gate freeze holds.
- Changing `testing/FR-935`'s seats or `testing/FR-901`'s lane slots.
- Ordering the waiters. A free slot goes to whichever waiter binds it
  first, as with the heavy-run seat.
- A plain `mix test` in a package directory. It is not started through
  the repository's tooling and takes no slot.

## Metric

- Wall time of four simultaneous `mix precommit` runs on one tree, with
  and without slots: design.md, "Measurement".

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1181`.

## Impact

- `gatehouse`: the new `priv/mix/gate_slot.exs`, and its test.
- The root `mix.exs`: its gate aliases, and the lane sets as alias rows.
- `ops`: a test of the root aliases.
- `docs/agents/testing-runs.md`: the gate slot.

## Consumers

- Axonn: its `mix.exs` loads `deps/gatehouse/priv/mix/gate_slot.exs` and
  wraps `precommit` and `prepush` with `Gatehouse.GateSlot.alias/2`, so its
  lanes queue for the same slots as Lagrange's on one machine.
  Cost: two lines in `mix.exs`; nothing until it adds them.
- RESHER, Reelsberry: the same through their pin.
  Cost: as for Axonn.
  Escape hatch: `GATEHOUSE_GATE_SLOTS` raises the pool; an alias left
  unwrapped takes no slot.
