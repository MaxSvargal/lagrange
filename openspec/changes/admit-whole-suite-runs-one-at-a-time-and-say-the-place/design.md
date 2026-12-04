## Context

Admission today has three doors. The lane-gate entry compares the five-minute
load with a ceiling and answers 75
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:673-686`).
`mix gatehouse.heavy` queues a heavy run and admits it first come, first
served under the seat's ceiling
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex`, moduledoc). A light
gate, `mix precommit`, takes a machine slot from the pool of
`packages/gatehouse/priv/mix/gate_slot.exs` and no heavy seat. The approved
changes `deployment/FR-533`, `deployment/FR-560` and `testing/FR-1526` move the
first door's wait into the queue; none is built. This change adds what they
leave out: the unit of admission is a whole-suite run, not a gate kind, and the
client is told where it stands.

## Evidence

MEASURED 2026-11-24, read only, on 130.17.17.61 (dev2) from logs of runs on
the check host (32 cores):

- `~/orch/prepush-train7-1124.log` line 1: `lane-gate: seat 1 of lagrange runs
  tree dc462d2e...`. Lines 1066 to 1076: `affected failed at load 198.97
  over ceiling 48 ... rerunning it once`; the first run took 1096 s at load
  198.97, the rerun 571 s at load 46.83. The gate's own plan said 9664 s
  predicted, 662 s of wall time on 32 lanes (line 247).
- The same log, lines 640 to 648: `test a step that waits for a slot records the
  wait (Gatehouse.StepRowsTest)`, `assert first < 200`, `left: 280`. The
  assertion is `packages/gatehouse/test/gatehouse/step_rows_test.exs:40`. The
  same file reruns green at load 46.83.
- `~/lanes/gate-rs220203-1124.log` (a RESHER precommit, seat 2 of resher, run
  as a light gate): line 500 `33 items, 21386 s predicted, about 856 s of wall
  time on 32 lanes`, which is 25.0 cores of work (21386 / 856). The log holds
  18 lines `machine slots: lane test-NofM waits, all 32 are held`: the lanes of
  that one run held every machine slot of the host. At the time of reading
  (2026-11-24 01:07 MSK, 566 lines) the run was still going; its client
  timeout is 600 s.
- Line 1348 of the Lagrange log: `most items at once 1, held there by the load
  ceiling (load 58.16 over ceiling 48 (one minute 44.77))`: a run admitted at
  the ceiling then ran its items one at a time, 180 s of wall time for 7037 s
  predicted (0.4 mean lanes).
- `grep` over `packages/gatehouse/test` on `main` (8712d72ee0): 12 assertions
  of the form `assert x < N` or `<= N` on a duration, in 8 files:
  `base_mirror_ahead_test.exs`, `gate_preflight_test.exs` (3),
  `gates_fast_red_test.exs`, `source_rules_test.exs`, `step_rows_test.exs`
  (2), `tests/prediction_bound_test.exs`, `tests/prediction_test.exs`,
  `tests/step_queue_test.exs`. `packages/gatehouse/test/test_helper.exs:25`
  pins the gate's load reading to 0.5, so none of them sees the machine.
- `dev2` host now: 16 cores, load average 58.45, 66.32, 71.56 (`uptime`,
  2026-11-24 01:07 MSK).

REPORTED by the owner on 2026-11-24 (not re-measured here, the gate host is
not read from this session): several lane gates waited for a load under 26 and
then all started together; the load reached 173 and 198.

Cores per whole suite: 21386 s of work over 856 s of wall is 25 cores for the
RESHER suite; a Lagrange prepush alone averaged 9.9 to 13.2 cores in the
approved evidence of `queue-a-detached-lane-gate-run-instead-of-refusing-it`.
The default of 24 cores per whole-suite seat rounds the larger of the two down
so a 32-core host runs one suite at a time.

## Goals / Non-Goals

Goals: on a 32-core host no two whole-suite runs hold test lanes at once; a
waiting client sees its place and an estimate; a timing-bound test of
gatehouse stays green on a loaded host or says why it did not run.

Non-goals: the ones in proposal.md.

## Decisions

### D1. The admission point is the start of the test lanes

The run is known to be whole-suite only after its selection, which the gate
makes after the cheap stage (`run-the-cheap-stage-before-a-seat-wait`).
`Gatehouse.Tests.Lanes.run/3` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:272`)
already holds the selection and the lane table, so it takes the ticket there.
Rejected: deciding at the lane-gate door. The door would have to run the
selection, which compiles; a precommit that selects 3 files would be queued
behind a whole suite for nothing.

### D2. One ticket kind, the existing queue

The ticket is a heavy-queue ticket of kind `suite`, admitted by the queue's
rules (arrival order, ceiling, starvation age). It is host-wide: the seat
count is `GATEHOUSE_HOST_HEAVY_RUNS`, which the converge sets from the cores
(`lagrange_loop_whole_suite_cores`, default 24) instead of the empty value of
`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:155`.
A run in a whole-suite selection that holds the ticket runs its lanes with
the machine slots as today. Rejected: a second queue. `testing/FR-1239` has
one queue; two would need their own order and their own status.

### D3. Whole suite means 80% of the files

`heavy: [whole_suite_share: 0.8]` in `.gatehouse.exs`, validated by the
settings schema. A `prepush` is whole-suite whatever it selects. Below the
share, a selection is light as today.

### D4. Place and estimate from what the queue already knows

Place is the ticket's index among the queued tickets of its seat, plus one.
The estimate is `Gatehouse.HeavyRun.Route.finish/4` for the local report, the
same figure the router uses
(`packages/gatehouse/lib/gatehouse/heavy_run/route.ex:73`); with no duration
for the kind the line reads `estimate unknown`, never a number made up. The
line is written to stderr, so a client that reads stdout is unchanged.

### D5. The default wait of an attached whole-suite claim

`deployment/FR-560` makes the wait opt-in because the router reads exit 75.
The router is the one caller that needs the refusal, so the default flips for
a `prepush` and the router passes `--refuse`. A light attached claim and a
claim without a queue keep exit 75. This replaces, for `prepush`, the
`--wait` switch of FR-560; the loop host converge is the single change.

### D6. A timing-bound test widens by the real load, or is excluded

`LoadBound.factor/0` reads `/proc/loadavg` directly and divides the larger of
the one and five minute figures by the logical CPUs, held from 1 to 8, as
`LagrangeTestKit.Load` does (`testing/FR-1484`). `widen/1` multiplies a bound
by it and rounds up. At a factor of 4 or more, `test_helper.exs` excludes the
tag `:timing` and prints `timing tests skipped: load L on N CPUs`. A bound
that is a ratio of two measured times (`step_queue_test.exs`) takes the tag,
not the factor. Rejected: depending on `lagrange_test_kit`, because
`gatehouse` takes no dependency on it. Rejected: waiting on state, the rule of
`testing/FR-1294`: `step_rows_test.exs:40` measures the queued time itself.

## Decisions on risk

- A whole-suite run waits on a hung holder. `testing/FR-1416` bounds the hold
  and `testing/FR-1410` drops a ticket with no waiter.
- An excluded timing test hides a regression on a busy host. The skip line
  names the load; the exclusion needs a factor of 4, which the check host
  reaches rarely, and the idle run still runs every bound.

## Forward review

### Related changes
- Approved `let-an-attached-heavy-gate-wait-in-the-heavy-queue`
  (`deployment/FR-560`, `FR-561`): extended in D5; its `--wait` stays for a
  light claim and for a router that wants to wait.
- Approved `queue-a-detached-lane-gate-run-instead-of-refusing-it`
  (`deployment/FR-533` to `FR-535`): the detached queue; this change adds the
  place line to its `queued N`.
- Approved `admit-every-heavy-ticket-on-the-recorded-seat-count`
  (`testing/FR-1526`): the seat count a ticket reads; this change sets it.
- Approved `admit-every-gate-run-through-one-seat` (`gates/FR-056`, `FR-057`):
  the later single seat; unbuilt.
- Approved `scale-test-waits-by-the-host-load` (`testing/FR-1484` to
  `FR-1486`): the kit's load factor; D6 reads the same rule for gatehouse's
  own tests.
- Open lane `lane/check-host-cap-1121` (`admit-check-host-runs-by-a-core-budget`,
  `deployment/FR-536`, `FR-537`, 2026-11-22): a core budget with weights across
  repositories, with `deployment/FR-536` and `FR-537` unlanded. Not extended
  here, because the lane is another session's; if it lands first, D2's seat
  count is replaced by its budget.

### Options
Whole-suite turn in the queue (chosen); raise the door ceiling (rejected: the
load lags the runs it measures, as that lane's evidence shows); a per-product
cap (rejected: the two suites that collided were of two products).

### Load and time budget
One queue read per place change, at most every 30 s per waiting run. One
`/proc/loadavg` read per test run for `LoadBound`.

### Complexity
One ticket kind, one setting, one helper module; no new queue.
