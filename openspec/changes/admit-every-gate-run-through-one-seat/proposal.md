## Why

Getting a gate run onto a machine goes through six stacked mechanisms,
each configured on its own (gates review F5):

1. `Gatehouse.GateSlot`, 1190 lines in `packages/gatehouse/priv/mix/gate_slot.exs`:
   slots on the ports from 47047 less 100, two light slots, an arrival
   order (`:456`), a peak sampler (`:613`) and an SSH offload (`:741`).
2. `Gatehouse.HeavyRun` seats on the ports below 47047, two apart, sized
   by `GATEHOUSE_HEAVY_RUNS` (`packages/gatehouse/lib/gatehouse/heavy_run.ex`).
3. Host-wide seats from port 47000 under `GATEHOUSE_HOST_HEAVY_RUNS`.
4. The ticket queue of `mix gatehouse.heavy` (`lib/gatehouse/heavy_run/queue.ex`, 954 lines).
5. `Gatehouse.HeavyRun.Seat` and `Route` for the load ceiling and routing.
6. The loop host's own queue: `lagrange-prepush` (553 lines of shell)
   with its own supersede, attach, wait and cancel rules, and
   `lagrange-lane-gate` (194 lines), both under
   `packages/lagrange_host/priv/ansible/roles/loop_host/files/`.

`GateSlot.Arrival` is a copy of `HeavyRun.Arrival` "kept in step" by
hand. Agents need memory notes to get a run through at all (bare
waiters starve, a serial queue that ignores edits, a shell timeout that
kills a backgrounded gate), and no one command answers "why is my run
waiting".

The pre-compile half is loaded from `priv/` (gates review F6):
`./mix.exs:1-3` runs `Code.require_file` on `step_alias.exs` and
`gate_slot.exs` before the deps compile, and `gate_slot.exs:1276`
evaluates `.gatehouse.exs` on its own with no validation. A product
gets slots only by copying that into its `mix.exs`; `mix gatehouse.install`
writes plain aliases (`lib/mix/tasks/gatehouse.install.ex:35`).

## What Changes

- **One seat (`gates/FR-056`).** One compiled `Gatehouse.Seat` per
  machine, across products and worktrees, with a CPU and a memory
  capacity; a run's memory share comes from its measured peak; a share
  is a port the holder owns; one run per worktree; one log per run id.
- **One queue, one order, one status (`gates/FR-057`).** Every waiter
  waits in the ticket queue of `testing/FR-1239`, served in arrival order
  with a starvation age; `mix gatehouse.heavy status` explains each wait.
- **The front door is an installed archive (`gates/FR-058`).** The
  admission before the compile ships as the `gatehouse_seat` Mix archive,
  installed through `mise.toml`; a seated rung's alias is
  `["gatehouse.door <rung>", "gatehouse.run <rung>"]`; `Code.require_file`
  in `mix.exs` goes and the conformance check reports it.
- **A heavy rung is enqueue plus wait (`gates/FR-059`).** `mix prepush`
  and `enqueue` plus `wait <id>` are the same run; a killed waiter's
  ticket stays queued.
- **Offload and hand-back are targets (`gates/FR-060`).** `seat: [targets:]`
  lists `local` and `host:` targets; the one router picks among them;
  the host scripts only call `mix gatehouse.heavy`.
- **REMOVED `testing/FR-1181`** (the slot pool) **and `testing/FR-1277`**
  (the arrival order kept twice), replaced by `gates/FR-056` to `FR-058`.
- **The existing `Gatehouse.Seat`** (the daily worktree prune,
  `testing/FR-1342`) is renamed `Gatehouse.Seat.Prune`, so the name means
  admission only.

Deleted: `priv/mix/gate_slot.exs` with its `Arrival`, `Peak` and
`Offload` modules, `priv/mix/step_alias.exs`, the `HeavyRun` port seats
and `GATEHOUSE_HEAVY_RUNS`, the host-wide seats and
`GATEHOUSE_HOST_HEAVY_RUNS`, `GATEHOUSE_GATE_SLOTS`, the queue, supersede
and wait logic of `lagrange-prepush` and `lagrange-lane-gate`, and the
`Code.require_file` lines of `mix.exs`.

Supersedes `keep-the-gate-seat-honest` (`testing/FR-935` modified,
`testing/FR-1275`, `testing/FR-1276`, `verification/FR-1258`: one run per
worktree and a log per run are `gates/FR-056`), the mechanism of
`size-local-gate-slots-by-measured-peak` (`testing/FR-1310`,
`testing/FR-1311`: the memory share of `gates/FR-056`; its last
measurement task still runs), the mechanism of
`take-heavy-run-turns-across-a-hosts-products` (`testing/FR-1231`: one
seat across products), the gate part of
`share-one-capacity-ledger-across-a-hosts-loops`, and
`admit-pre-compile-gate-waiters-in-arrival-order` (`testing/FR-1317`).
The orchestrator writes their notes.

Builds on `queue-heavy-runs-and-wait-on-them-by-id` (`testing/FR-1239`
to `FR-1241`, `deployment/FR-386`) and
`route-heavy-runs-to-the-seat-that-finishes-first` (`testing/FR-1346` to
`FR-1350`, `FR-1353`, `deployment/FR-422`), which finish as they stand.

## Non-Goals

- In-run budgets: `Gatehouse.Budget` (test units per run),
  `Gates.Yield` and `Gates.Overload` keep their roles inside an admitted
  run; `Overload`'s rerun goes through the router as any queued run.
- The loop-turn ledger of `share-one-capacity-ledger-across-a-hosts-loops`.
- The rung properties `seat:` and `offload:`: declared by
  `give-every-repository-one-gate-ladder-and-lane-worker`; this change
  admits by them.
- The settings schema that holds `seat:` and its targets:
  `declare-gatehouse-settings-in-one-schema`.
- The landing queue (`land-every-lane-through-one-queue`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: adds `gates/FR-056` to `gates/FR-060`; removes `testing/FR-1181`.
- `testing`: removes `testing/FR-1277`.

## Impact

- New package `packages/gatehouse_seat` (no dependencies): `Gatehouse.Seat`,
  the queue client and `mix gatehouse.door`, built as a Mix archive.
- `packages/gatehouse`: `Gatehouse.HeavyRun` keeps the queue, records and
  router and calls `Gatehouse.Seat`; `priv/mix/*.exs` deleted;
  `Gatehouse.Seat` renamed `Gatehouse.Seat.Prune`; `mix gatehouse.install`
  and `mix gatehouse.ladder --write` write the two-command alias.
- `packages/lagrange_host`: `lagrange-prepush` and `lagrange-lane-gate`
  shrink to `mix gatehouse.heavy` calls; the role installs the archive.
- Lagrange: `mix.exs` (the `Code.require_file` lines and `GateSlot.alias`
  calls go), `mise.toml`, `.gatehouse.exs` `seat:`.

## Consumers

- Lagrange: `packages/gatehouse/priv/mix/gate_slot.exs` admits its gates
  today, loaded from `./mix.exs:3`.
- Axonn: its `mix prepush` shares the developer machine with Lagrange's
  lanes and needs the same seat to take turns.

Cost: one small package with `Gatehouse.Seat` and one Mix task, the
`seat:` settings section, one archive pin in `mise.toml`.
Escape hatch: a product aliases a rung to plain `gatehouse.run <rung>`
with no `seat:`; the run then takes no share and is not queued.

## Depends on

- `declare-gatehouse-settings-in-one-schema`: the door reads the resolved
  settings file instead of evaluating `.gatehouse.exs`, and `seat:`
  (capacity, default memory, starvation age, targets) is a schema section.
- `give-every-repository-one-gate-ladder-and-lane-worker`: admission
  reads the rung's `seat:` and `offload:` properties, never its name.
