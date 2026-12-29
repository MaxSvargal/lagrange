## Why

The Mac's one-minute load ran between 15 and 40 on 2026-11-21 while five
to seven agents queued for its gate slots. Every lane's `mix precommit`
runs its test lanes, credo and the process checks locally; it moves to
the loop host only after waiting for a slot or when the load is above
the cores (`openspec/changes/archive/2026-12-29-spend-a-gates-wall-time-on-its-idle-cores/specs/testing/spec.md:1`),
and heavy runs pick the seat that finishes first, which can be the Mac
(`openspec/changes/route-heavy-runs-to-the-seat-that-finishes-first/proposal.md:26`).
The Mac's own seat is named in `./.gatehouse.exs:232`. So the Mac is
both the editors' machine and a gate worker, and the agents wait twice:
for a slot, then for a loaded run.

## What Changes

- **A workstation keeps only the light steps (`testing/FR-1447`).** A
  seat that sets `heavy: [local_steps: [...]]` (Lagrange's Mac seat:
  `[:compile, :format]`) runs only those steps of `mix precommit`
  locally. With a handback host it runs every other step on the host at
  once, through the path of `testing/FR-1247`, without waiting for a
  local slot or a load trigger, and imports the pass. Heavy runs from
  that seat (`mix prepush`, `enqueue`) are routed to the remote seats
  only. An unreachable host makes the run local, after one line naming
  the host and the error. `GATEHOUSE_LOCAL_ONLY=1` keeps every run local.

## Non-Goals

- The routing rule among remote seats (`testing/FR-1347`).
- The one-seat admission (`admit-every-gate-run-through-one-seat`).
- Making any step cheaper.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `testing/FR-1447` (added).

## Impact

- `packages/gatehouse/lib/gatehouse/`: the precommit split by `local_steps` and the router's seat filter.
- `./.gatehouse.exs`: `heavy: [local_steps: [:compile, :format]]` on the Mac seat.

## Metric

`workstation_gate_slot_wait_seconds`, lower: the seconds lanes on the
Mac waited for a gate slot per day, from the slot events. Falsified if,
a week after landing, the median wait is not under a tenth of the week
before, or the Mac's load during gates stays above its cores.
