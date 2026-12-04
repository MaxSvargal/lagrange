## Why

On 2026-11-19 at 19:58 on the loop host dev1 (`dev1@130.17.17.61`, 16
cores), `lagrange-lane-gate lagrange heavy status` showed no holders and two
queued heavy runs:

1. `mix gatehouse.step package_surface --all`, enqueued through
   `mix gatehouse.heavy`, had waited 51 minutes with
   `waiting: load 24.27 over ceiling 24`.
2. `tree_guards`, whose client had been killed. Nothing waited on it and its
   ticket had no live process, but it stayed in the queue and would have run
   for nobody once it reached the head: `tend/2`
   (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:780`) ends only a
   running ticket whose runner is gone.

The one-minute load swung between 19 and 26 while 32 `beam.smp` processes of
dev1 (coding-loop turns and their test runs) kept it near the ceiling. Three
rules meet here, and none of them bounds the heavy run's wait:

- `testing/FR-1348` admits a heavy run only while the one-minute load is
  under the ceiling (1.5 per CPU, 24 here), and a seat with no heavy holder
  "SHALL still wait". Nothing ends that wait but a dip in the load
  (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:567`,
  `admit_local/3`).
- New light work keeps starting meanwhile. A coding-loop turn waits only
  over 2.0 per core, 32 here (`coding-loop/FR-412`), and the halved bound of
  `coding-loop/FR-413` applies only while a proof runs, not while one waits
  (`packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:39`).
  The gate slot pool stops at the ceiling only while one of its slots is
  held (`testing/FR-1348`). Light work therefore takes the capacity as it
  frees, and the heavy run waits as long as light work keeps arriving.
- The one-minute figure moves by several points within a minute, so the
  admission answer flips with each burst of test processes, and the status
  line reports a reading that is stale a minute later.

## Existing coverage, checked

- `admit-every-gate-run-through-one-seat` (approved, not implemented)
  orders waiters by a starvation age (`gates/FR-057/S2`) among themselves
  for seat shares. It does not bound a wait on the load ceiling, and light
  rungs with a free light share take it without a ticket (`gates/FR-059/S3`).
- `budget-host-resources-at-converge` (approved) keeps a large run at the
  head against smaller ones; it does not hold light work outside the queue.
- `keep-a-run-whose-base-moved` bounds re-proofs ahead of whole runs
  (`testing/FR-1299/S2`), inside the queue only.
- `end-a-lane-gate-run-when-its-client-hangs-up` (branch
  `lane/lane-gate-hangup`, approved) ends a lane-gate seat's run when its
  SSH client is gone (`deployment/FR-446`). It does not touch the heavy
  queue: a `mix gatehouse.heavy` ticket's runner is a user unit of its own
  and outlives the lane-gate unit that enqueued it.
- `gates/FR-057` says a waiter whose process is gone leaves the queue, and
  `gates/FR-059/S2` that a killed waiter's ticket keeps its place for a
  later `wait`. Neither is implemented, and today's queue keeps every ticket
  (`testing/FR-1239`). `testing/FR-1410` below reconciles the two with a
  grace.

## What Changes

- **A heavy run starved by the load is admitted within a bound**
  (`testing/FR-1408`). The head of a queue that waits only on the ceiling
  for `heavy: [starve_after_s:]` (900 s when unset; task 1.1's reading
  found no load-kept wait to set it from) is aged. While a run is aged, the machine's light admissions
  hold: the gate slot pool hands out no new slot while one is held, a coding
  loop treats it as a running proof (`coding-loop/FR-605`), and the
  lane-gate entry refuses a new precommit claim while a seat is held
  (`deployment/FR-449`). At twice the bound the aged run is admitted on the
  first free heavy seat whatever the load. `status` names the aged run and
  how long it has waited.
- **A ticket nobody waits on any more leaves the queue** (`testing/FR-1410`).
  `mix gatehouse.heavy -- CMD`, a rung's enqueue-plus-wait and `wait ID`
  record themselves in the ticket as waiters. A queued ticket that had a
  waiter and has had none alive for `heavy: [abandon_after_s:]` (300 s) is
  cancelled with a note and is never admitted. A ticket from `enqueue` alone
  never had a waiter and stays, as `testing/FR-1239` requires.
- **Admission reads the five-minute load** (`testing/FR-1409`). Every
  comparison with the ceiling of `testing/FR-1348` reads the five-minute
  average, the kernel's own smoothing on Linux and macOS, and the waiting
  line shows the one-minute figure beside it. The lane-gate entry's heavy
  claim reads the same figure (`deployment/FR-449`).

## Non-Goals

- Stopping or pausing running turns or running light gates. Only new light
  admissions hold, so no running work is lost.
- Changing the ceiling (`load_per_cpu` 1.5) or the coding loop's own bound
  (`load_per_core` 2.0). The gap between them is a cause, named above; the
  aged hold closes it only while a heavy run starves. Aligning the two is
  open question 4.
- Stopping a running heavy run whose waiters are gone. It still records a
  pass for its sha, which the next gate of that sha reuses.
- The idle-core floor of the lane-gate precommit claim, the overload rerun
  of `testing/FR-1349` and the duration history's `load_max`: they keep the
  one-minute figure.
- Holding light work of another account on the same host. The hold reads
  the queues of the account that runs it; RESHER's account on dev1 is not
  held by Lagrange's queue (open question 5).
- The lane-gate client hangup, which `end-a-lane-gate-run-when-its-client-hangs-up` covers.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1408`, `testing/FR-1409` and
  `testing/FR-1410`. `testing/FR-1408` narrows the unbounded wait of
  `testing/FR-1348`, and `testing/FR-1409` the load it reads;
  `testing/FR-1348` is in the approved change
  `route-heavy-runs-to-the-seat-that-finishes-first`, not yet archived, so
  it is not modified in place.
- `loop-resources`: adds `coding-loop/FR-605`, beside `coding-loop/FR-412`
  and `coding-loop/FR-413`.
- `deployment`: adds `deployment/FR-449`.

## Impact

- gatehouse: `Gatehouse.HeavyRun.Queue` (the aged mark, the hard bound,
  waiters and the abandon pass, `status`), `Gatehouse.HeavyRun.Seat` (the
  five-minute reading; `seat --json` gains it),
  `Gatehouse.HeavyRun.Seat.Sampler` (keeps the one-minute reading),
  `Gatehouse.GateSlot` in `priv/mix/gate_slot.exs` (the slot pool's hold and
  its load reading), `mix gatehouse.heavy` (`wait` registers its waiter).
  New tests `test/gatehouse/heavy_aging_test.exs`,
  `test/gatehouse/heavy_load_window_test.exs` and
  `test/gatehouse/heavy_abandon_test.exs`.
- lagrange_loop: `Lagrange.Loop.HostProfile.reading/0` and
  `Lagrange.Loop.LoadAdmission`; a new test
  `test/lagrange/loop/load_admission_aged_test.exs`.
- lagrange_host: the `loop_host` role's `files/lagrange-lane-gate`; a new
  test `test/loop_host_lane_gate_aged_test.exs`; a converge of dev1.
- Settings: `.gatehouse.exs` `heavy: [starve_after_s:, abandon_after_s:]`.

## Consumers

- Lagrange itself: its prepush steps and lane hand-backs queue on dev1 and
  on the Mac. A heavy run waits at most twice the bound, and a ticket left
  by a killed client no longer runs for nobody.
  Cost: none in code; a converge of dev1.
  Escape hatch: `heavy: [starve_after_s: nil]` turns aging off, and
  `abandon_after_s: nil` keeps every ticket, both in `.gatehouse.exs`.
- RESHER: its heavy runs queue the same way through gatehouse, and its loop
  on dev1 reads the same loop rules.
  Cost: none.
  Escape hatch: as for Lagrange.
