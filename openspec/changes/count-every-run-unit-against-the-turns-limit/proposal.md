## Why

The turn limit counts only the loop units the watch starts, so every other
run on the host goes over it. MEASURED 2026-11-18 on the dev1 loop host
(16 cores), from `systemctl --user list-units`, the load average and the
gate logs:

- Load average 47 on 16 cores, with 39 BEAM VMs running.
- The watch counted 9 loop units (`lagrange-loop-[0-9a-f]{8}`). Beside
  them ran 5 `lagrange-loop-resume-*` units, 3 `lagrange-loop-rerun-*`
  units and an answer worker. None of the nine were counted against
  `turns`, so the watch saw room it did not have.
- Gate runs went red under that overload: steps over their time or memory
  bounds that pass on an idle host.

`Lagrange.Loop.Watch.room/1` is the limit minus the runs in flight, and
`in_flight/2` keeps only the unit names matching
`^lagrange-loop-[0-9a-f]{8}\.service` (`loop/watch.ex:505-532`). A unit started
by hand under another name, or any staging gate scope
(`lagrange-gate-*`, `staging.ex:341`), is invisible to it, though both run
in `lagrange-runs.slice` or do the same work.

## What Changes

- **Every run unit counts (`coding-loop/FR-552`).** The runs in flight are
  every active unit in `lagrange-runs.slice`, and every other active unit
  named `lagrange-loop-*` or `lagrange-gate-*` that is not a watch's own
  service unit, each once, plus the live loops that run outside a unit.
  The wait line at the limit names the count by kind.
- **A run started by hand is queued or counted (`coding-loop/FR-553`).**
  `mix lagrange.loop run`, `mix lagrange.loop answer` and the answer of a
  decided run, started outside the watch, run in a scope unit of the run
  slice, so they count while they run. With no room they start no turn
  and no gate: they wait in the queue, saying so, and start when a slot
  frees; `--no-wait` exits 75 instead.

This is the loop-side cap. `admit-every-gate-run-through-one-seat`
(`gates/FR-056` to `gates/FR-060`, approved, 0 of 8 tasks) is the
gate-side cap: one seat per machine admits every gate run by CPU and
memory. The seat bounds gate runs; it does not bound coder turns or the
BEAM VM each loop holds. This change bounds those, and a gate a loop
runs stays inside its loop's unit, counted once.

## Non-Goals

- The gate seat, its queue and its capacities (`admit-every-gate-run-through-one-seat`).
- A new default for `turns` or a change to the memory default of
  `coding-loop/FR-321`.
- Stopping a unit that is running when the limit is reached. No running
  unit is stopped; the next start waits.
- The load bound of `coding-loop/FR-523`, which stays a second, separate
  hold.
- Hosts whose user manager does not answer (`launchd`): they keep
  today's count of live loops.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: the runs in flight count every unit of the run slice and
  every loop or gate unit of the host, and a run started outside the
  watch takes a slot or waits for one.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Watch` (`in_flight/2`,
  `run_units/0`, the wait line), `Lagrange.Loop.Limits` (the unit read and
  the room, shared with the commands), `Mix.Tasks.Lagrange.Loop` (`run`,
  `answer`, `--no-wait`), `Lagrange.Loop.Decide` (the run effect),
  `Lagrange.Loop.Gate.scoped/3` (reused for the scope).
- No resource, attribute or migration.
- Products: none beyond the pin bump; RESHER and Lagrange share the host's
  count.
