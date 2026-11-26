## Why

The owner's goal of 2026-11-25 is a loop that recovers from every routine
fault without a hand step. Each recovery path exists or is being built in
a separate change, and none is proved end to end: the rehearsal
(`packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex:39`) runs one coder
turn on a scratch repository and records it, with no fault. In the 7 days
to 2026-11-25 (MEASURED, design.md `## Evidence`) the faults this change
injects each stopped work until a person or the orchestrator acted: a
coder killed mid answer (exit 143, 12 harness faults; "the answer process
is gone", 10 reaps), a diverged base (45 h open), an overloaded host (the
turn load hold 5099 of 10080 min), a lost mirror or disk (the RESHER watch
died on `no space left on device` on 11-22), and a killed or crashed loop
process (7 watch crashes restarted by systemd, 23 hand stops of the watch units, 53 run
starts crashed on 11-22 and 11-23).

## What Changes

- **`coding-loop/FR-888`: a fault rehearsal proves each recovery with no
  hand step.** `mix lagrange.loop rehearse --faults` runs a scratch loop
  host (scratch upstream, clone, scripted agent, sandboxed store) through a
  change of 4 tasks and injects, in turn: a killed coder turn, a diverged
  base, a load reading over the bound for 20 scripted minutes, an
  unreachable mirror for 10 scripted minutes, and a killed watch process.
  It passes only when every task converges, no act by the orchestrator or
  a person is recorded, no item addressed to either stays open, and each
  fault's recovery ends inside its bound; it writes one record per fault
  with its recovery time.
- **`coding-loop/FR-889`: the fault rehearsal runs each night and its
  result is a row.** The nightly unit that proves main whole runs the
  fault rehearsal after it; a red fault rehearsal opens one item for the
  person naming the fault and the step that did not recover.
- **`coding-loop/FR-895`: when the rehearsal's exit criterion holds, the
  loop proposes its retirement and never retires it.** After 14
  consecutive days with every autonomy target met, a green fault rehearsal
  each night and no hand act, the nightly unit opens one item for the
  person naming the evidence window.

## Non-Goals

- Real coder turns: the scripted agent is the rehearsal's; the turn path
  under test is the runner's.
- Faults of the gate seats on the check host.
- Retiring the rehearsal: that is the draft change `retire-the-injected-fault-rehearsal`, started only after a person accepts the item of `coding-loop/FR-895`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-888`, `coding-loop/FR-889`, `coding-loop/FR-895`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex` and
  `packages/lagrange_loop/lib/lagrange/loop/rehearsal/faults.ex` (new): the
  scratch host, the fault schedule and the records.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: `--faults`.
- `packages/lagrange_host`: the nightly unit's second step.
- `packages/lagrange_loop/lib/lagrange/loop/rehearsal/exit.ex` (new): the exit criterion reader and its one item.
- Tests: `packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_test.exs`
  (new) and `fault_rehearsal_exit_test.exs` (new).

The apps touched are `lagrange_loop` and `lagrange_host`; the module is
`Faults`.

## Consumers

- The coding loop's own proof of its recovery paths, run on 130.17.17.61
  each night, `packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex`.
  - Cost: one scratch loop host for about 30 min of wall time a night, run
    at the nightly unit's slot.
  - Escape hatch: `faults: []` in the loop settings skips every fault;
    `faults: [:coder_kill]` runs one.

## Metric

| Item | Baseline (MEASURED 2026-11-25) | Target |
|---|---|---|
| Fault kinds proved to recover with no hand step | 0 of 5 | 5 of 5 every night |

## Owner decision

On 2026-11-25 the owner approved this change and said about the rehearsal:
(quoted in English; the repository text is English only): "I think this should be temporary until all the problems are gone; do not forget to plan its removal."
Gloss: the rehearsal should be temporary, kept until all the problems are
gone; plan its removal. The fault rehearsal is therefore a temporary
safeguard, not a permanent part of the loop.

## Exit criterion

The rehearsal has served its purpose when, on 14 consecutive days, both
hold, read from the vitals of `report-the-loops-autonomy-vitals`
(`mix lagrange.loop metrics --autonomy`, `coding-loop/FR-887`):

- every autonomy target of the `vitals` settings is met (no figure carries
  `!`), and
- the nightly `rehearse --faults` run is green on each of the 14 nights,
  and no `act` event by the orchestrator or a person is recorded in the 14
  days.

When the criterion holds the loop opens one item for the person proposing
the retirement and naming the evidence window (`coding-loop/FR-895`). The
loop never retires the rehearsal itself: the removal is the draft change
`retire-the-injected-fault-rehearsal`, which starts only after the person
accepts that item.
