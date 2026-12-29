## Why

A gate's test step leaves most of the machine idle while work waits. On
the loop host (16 cores) a prepush step ran 2289 s and more at 91-92% idle
with one `mix test` VM working, and 14 server prepushes of 2026-11-12/13
spent 1.1 to 6.0 cores, median about 1.7, of the 16 (design,
Measurements). Meanwhile the owner's 14-core workstation runs at load
15-18 and lanes wait 12-25 minutes for its one gate slot.

The causes are in the code, not the machine:

- The lane count is read once, from one CPU snapshot taken while other
  steps run, and kept for the whole gate VM (`Gatehouse.Tests.Lanes`
  caches `Gatehouse.Budget.plan/2`). "lanes 1 (cpu-bound: 5 of 16
  schedulers idle ...)" then holds for 40 minutes.
- With one lane the directories are not partitioned, and the rank lanes of
  one package (`-r0` to `-rN`, `testing/FR-1073`) chain one after another,
  so the step's wall time is the sum of each package's ranks, not the
  total over the cores.
- Predictions miss by an order of magnitude (gatehouse-r4 predicted 154 s,
  the step ran 38+ minutes) and nothing records the miss.
- Sync modules dominate a lane (155.6 of 177.3 s in one gatehouse lane)
  and two serial files hold 1483 s, and nothing ranks them as the work
  that bounds the wall time.
- The nightly tiers run their container scenarios mostly one at a time.
- A lane's `mix precommit` waits for the workstation's slot while the
  loop host is idle.

## What Changes

- **Lanes start as cores free** (`testing/FR-1242`). The slot pool admits
  the next lane whenever live idle CPU and memory allow, up to the machine
  cap of `testing/FR-901`, instead of a count fixed at the step's start.
  Free memory includes the run's own control group ceilings (the
  `prepush.slice` 14G/18G). The progress line tells running lanes from
  waiting ones. The step records CPU over wall time.
- **One queue, longest first** (`testing/FR-1243`). A step's work is one
  queue across packages, ranks and tiers, ordered by rank and then by
  predicted time, longest first; items of one directory run side by side
  under their own partitions instead of chaining. This is the run-time form
  of the pack of `testing/FR-1220`.
- **Predictions are checked** (`testing/FR-1244`). Each lane records
  predicted and actual time; a directory's next prediction is scaled by
  its measured ratio; a file with no row is predicted from its test count
  and its directory's measured per-test time; a miss past a stated factor
  is named.
- **The serial work is ranked** (`testing/FR-1245`). `mix
  gatehouse.durations --serial` ranks modules by the seconds they add to a
  run's wall time, sync ones first in effect, and the test step prints its
  top five. No test is converted here.
- **Nightly scenarios run side by side** (`testing/FR-1246`). A tier lane
  splits by the scenarios its files name, and independent scenarios run
  together while their declared memory fits the run's slice ceiling and the
  Docker turns of `testing/FR-1094`.
- **A lane's precommit can run on the loop host** (`testing/FR-1247`,
  `deployment/FR-370`). When the local slot wait is long or the
  workstation is saturated, `mix precommit` sends its exact tree to a
  lane-gate seat on the configured loop host, in `lagrange-runs.slice`, and
  imports the pass. The handback's heavy tiers already run there
  (`testing/FR-1211`).

Each requirement names the metric that proves it; the target figures are
open questions in design.md, each with a recommendation.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: live lane admission, one longest-first queue, prediction
  checks, the serial report, side-by-side tier scenarios and the offloaded
  precommit (`testing/FR-1242` to `testing/FR-1247`).
- `deployment`: the loop host's lane-gate seat (`deployment/FR-370`).

## Non-Goals

- Making any test async or splitting a file. The report ranks the work;
  `make-tests-fast-by-construction` (`testing/FR-1098`, `FR-1102`,
  `verification/FR-1150`) owns turning it into changes.
- Changing what a gate checks, its steps, their order or its exit code.
- Raising any timeout, or the machine cap and memory reserve of
  `testing/FR-901`.
- Heavy-run seats and queues on the host: `queue-heavy-runs-and-wait-on-them-by-id`
  and `take-heavy-run-turns-across-a-hosts-products` own them.
- The handback's heavy tiers on the host: `testing/FR-1210` and `FR-1211`.
- Moving containers of the rootless engine into `prepush.slice`.
- Pushing a lane branch. The precommit seat takes a bundle over SSH; no
  ref is pushed.

## Impact

- `packages/gatehouse`: `Gatehouse.Budget` (cgroup ceilings, live idle),
  `Gatehouse.Tests.Lanes` (pool admission, queue, partitions, progress line,
  CPU over wall), `Gatehouse.Tests.Risk` (order without chaining),
  `Gatehouse.Tests.Affected` (prediction and its default),
  `Gatehouse.Tests.Store` (prediction rows), `Gatehouse.Tests.Watch` (CPU of
  a lane's process tree), `mix gatehouse.durations` (`--serial`,
  `--predictions`), the gate slot script `priv/mix/gate_slot.exs` and
  `Gatehouse.Handback`'s host settings (precommit seat).
- `ops/lib/lanes.ex`: tier lanes split by scenario.
- `packages/lagrange_host`: the `loop_host` role installs the lane-gate
  entry and its seats.
- `.gatehouse.exs`: the targets the warnings read.
- Products (RESHER, Axonn, Reelsberry) get the scheduling through their
  Lagrange pin; the precommit seat only where `.gatehouse.exs` names a loop
  host.
