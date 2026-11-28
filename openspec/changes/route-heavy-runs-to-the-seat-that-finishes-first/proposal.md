## Why

Heavy checks run on two seats: the developer Mac (14 CPUs) and the loop host
dev1 (16 CPUs, 31 GB). Each seat has its own heavy-run queue
(`testing/FR-1239`, `packages/gatehouse/lib/gatehouse/heavy_run.ex:36`), and
nothing moves a run from one to the other. A lane on
the Mac queues on the Mac however loaded it is, and a prepush queued on dev1
waits there while the Mac idles.

The two seats are not equally fast, and the Mac is not fast when it is
overloaded:

- MEASURED 2026-11-17 on the developer Mac, landing train `land/1117a`: a
  green `mix prepush` took 786 s and 777 s; the dev1 prepush of `land/1116a`
  took 111 min (`docs/agents/measurements.md`, step key section).
- MEASURED 2026-11-17 on the developer Mac (owner's report), load average 40
  to 65 on 14 CPUs: `registries`, `pubsub_check` and `package_repeat` went red
  after an 1800 s seat wait, and `sobelow` took 383 s against 19 s on a calm
  run. The same day a Mac prepush took 3626 s, red in `sobelow` and
  `affected`, before two green runs of 786 s and 777 s.
- MEASURED 2026-11-14 on dev1 (`admit-loop-turns-by-measured-load`): the same
  step varies 4 to 10 times with load (`sobelow` 153 to 1563 s).

An agent then reads a red that the code did not cause, reruns the whole gate,
and loses the time again. The only load rule for gates today is the
precommit offload of `testing/FR-1247`, which moves a precommit to dev1 when
the one-minute load is above the CPU count; heavy runs have none.

## What Changes

- **A seat reports itself** (`testing/FR-1346`). `mix gatehouse.heavy seat`
  prints the seat's CPUs, one-minute load, load ceiling, held runs, queued
  runs and, per gate kind, the median duration of its own recent green runs.
  Each ended run appends its kind and duration to the seat's history, so the
  Mac's speed edge comes from its own record, not a constant.
- **Each heavy run goes to the seat that finishes it first**
  (`testing/FR-1347`). When a queued run reaches the head of its queue, the
  router computes, for every seat the repository names, the queue ahead plus
  the run's measured duration there, and starts the run on the seat with the
  lowest expected finish time. A remote run is a ticket in the local queue,
  so `wait`, `status` and `cancel` work as today.
- **A seat admits a heavy run only under its load ceiling**
  (`testing/FR-1348`). The ceiling is the load per CPU it reads at start
  (default 1.5) times its CPUs. Over it, the run waits or goes to the other
  seat. The same ceiling caps the gate slots a lane's precommit takes on the
  Mac, and replaces the "load above the cores" trigger of the precommit
  offload.
- **A red step on an overloaded seat reruns once on the less loaded seat**
  (`testing/FR-1349`). A gate samples the load while each step runs. A step
  that failed while the load was over the ceiling reruns once, alone, on the
  seat with the lowest load per ceiling before it counts as red. Green there,
  it is reported `ENVIRONMENT (overload)` with both loads and both durations,
  and it does not fail the gate; red there, it is red with both outputs.
- **No seat idles while the other holds a queue** (`testing/FR-1350`). The
  Mac, the one seat that can reach both, pulls the head of dev1's queue when
  it would finish it first, and runs it under a lease; the ticket on dev1 is
  settled with the Mac's exit and log, so dev1's waiters see the result.
- **dev1 runs a routed tree** (`deployment/FR-422`). `lagrange-lane-gate`
  takes a gate argument (`prepush` or `step:NAME`) beside the bundle of
  `deployment/FR-370`, runs it in a host heavy seat, and the queue gains
  `claim`, `renew` and `settle` for the pull. `lagrange-prepush` enqueues
  when the host seats are full, so a waiting prepush is a ticket the Mac can
  see.

## Non-Goals

- More than two seats, or seats chosen by anything but a repository's
  `.gatehouse.exs`. The rules are written for N seats; only two are tested.
- Routing light runs: a precommit keeps its gate slot and its offload of
  `testing/FR-1247`, with only the trigger changed.
- Preempting or pausing a running run, or moving it once started.
- Changing the order of a seat's own queue (`testing/FR-1239`) or the cheap
  stage before a seat wait (`testing/FR-1318`).
- Loop turn admission (`coding-loop/FR-412`), which keeps its own bound.
- Any repository that does not name a seat: Axonn names none and is never
  routed to dev1.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1346` to `testing/FR-1350` (added).
- `deployment`: `deployment/FR-422` (added; widens `deployment/FR-370`).

## Metric

- **Overload reds that an agent reruns.** A `step_red` event whose step ran
  over its seat's ceiling, followed by a gate run of the same tree within 2
  hours. Baseline: at least 3 on 2026-11-17 (owner's report above); target 0
  once this lands, since such a step reruns inside the gate. Falsified by one
  occurrence (`testing/FR-1349/S1`).
- **Idle seat beside a queue.** Minutes a seat under its ceiling held no
  heavy run while the other seat held a queued run it would finish first.
  Baseline: not recorded today (no seat sees the other); target 0 minutes
  past the pull period of 2 minutes (`testing/FR-1350/S1`).
- **Lane prepush wall time, enqueue to verdict.** Baseline MEASURED
  2026-11-17: 777 to 786 s green on a calm Mac, 3626 s on an overloaded one,
  111 min on dev1. Target: the median over a week not above the calm seat's
  median plus its queue; measured in task 6.2.

## Impact

- gatehouse: `Gatehouse.HeavyRun.Queue` (ticket `kind`, `routed` and
  `claimed` states, the router at the head of the queue, `claim`, `renew`,
  `settle`, the pull pass), a new `Gatehouse.HeavyRun.Seat` (report, history,
  load reader, ceiling), `mix gatehouse.heavy` (`seat`, `pull`, `claim`,
  `renew`, `settle`), `Gatehouse.Gates` (the load sampler, the overload
  rerun, the verdict rule), `Gatehouse.GateSlot` and
  `Gatehouse.GateSlot.Offload` in `priv/mix/gate_slot.exs` (the ceiling).
- lagrange_host: role `loop_host`, `lagrange-lane-gate` (gate argument, host
  heavy seat) and `lagrange-prepush` (enqueue when the host seats are full).
- Configuration: `.gatehouse.exs` `heavy: [seats:, load_per_cpu:]`; the Mac
  seat's pull agent, a `launchd` user agent written by `mix gatehouse.heavy
  seat --install`.
- Depends on `queue-heavy-runs-and-wait-on-them-by-id` (the queue) and on
  the lane-gate entry of `deployment/FR-370`.
