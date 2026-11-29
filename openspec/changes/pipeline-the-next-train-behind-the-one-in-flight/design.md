## Context

`keep-one-train-in-flight` keeps one train per repository in its prepush (`coding-loop/FR-848`). The queue's gate time
is then the sum of the gates in a row, and a red train costs one gate per half. The owner asked for two trains, the
current one in its checks and the second one filling and gating beside it, a third only for the retry of a red one. The
stopgap `~/orch/trainq.sh` (version `trainq-next3.sh` of lane trainpipe-1127) already does it behind four switches; this
change moves the behaviour into the lander.

## Goals / Non-Goals

Goals: less wall time per landed green entry at the same gate minutes; no second gate that the host cannot carry; a
cause on every red. Non-goals: lowering `GATEHOUSE_VM_CEILING`, changing `land: [max_lanes:]`, a third train for any
reason but the halves, speculation on a red base.

## Targets

| Figure | Baseline | Target | How measured |
|---|---|---|---|
| Minutes to land 7 green of 8 entries, one red, trains of 3 (sandbox, 1 s per minute) | 228 | 139 or less | the trainpipe-1127 `timing8` sandbox, then `mix gatehouse.land status` over 3 live days |
| Gate minutes on 178 for the same | 173 | 173 or less | same |
| Gates of one repository at once | 1 | at most 2 | `flight` rows |
| Exit 137 requeues of RESHER per day | 6 on 2026-11-26 | 0 | red rows with class `harness` |

The targets are the person's to set when approving.

## Decisions

### D1. The flight record gains a next slot with a base

The flight record holds the flight and at most one next train, each with its train name and the base sha the train was
built on. The next train's runner pushes the base branch only when that sha is an ancestor of the base branch's tip
(the flight landed), as a fast-forward. A flight that ends otherwise clears the slot and stops the next train's jobs;
its refs stay on the mirror and new train names avoid any reuse.

### D2. Halves use the same two slots

A bisection puts its two halves in the two slots; the queue's next train then forms on the first half's `land/` tip
only when a slot is free, so at most two prepush runs of a repository exist, matching the stopgap's fixed
`MAXGATES=2`.

### D3. The guard reads, never runs mix

The guard reads seats, load and free memory through the lane gate's own entry (`lagrange-lane-gate`) without running
mix on the gate host. The need is `gate_vms` times the VM ceiling plus the gate's reserve (6400 MB in the stopgap;
39168 MB at a ceiling of 16384). A failed reading is no room. The first prepush reads nothing, so a quiet host is never
slowed by the guard.

### D4. Red classes come from the gate's own text

`harness` from the exit code, `flaky` and `real` from the "passes alone N times, failed under load" and "fails alone:
TEST (LANE)" lines (`testing/FR-1006`), `base` from a person-kept ledger or from the same test red alone on the same
base in a train of other entries. A past line with no base decision is `real`.

## Risks / Trade-offs

- About 43 in 100 pipelined gates are void at the measured 15 red in 35 Lagrange trains: a red flight throws away the
  next gate. In the sandbox this is offset by the halves running together ("pipe only" spends 14 more gate minutes and
  "halves only" 26 than both).
- Two heavy runs of RESHER at 8192 MB per VM can reach the OOM killer; the guard is the bound and a failed reading
  blocks.
- Pipelining does not help a queue whose base is red; class `base` makes that visible.

## Open Questions

- Whether `gate_vms` of 2 is right for Lagrange at 178's peaks near 46 (recommended: yes, revisit after 3 days of
  `flight` rows).
- Whether the wave of `fold-a-long-landing-queue-into-one-merge-wave` counts as one train here (recommended: yes).

## Evidence

MEASURED 2026-11-26 and 2026-11-27 by lane trainpipe-1127 (report `~dev1/lanes/trainpipe-1127.md`, files in
`~dev1/lanes/trainpipe-1127-work/`):

| Fact | Value |
|---|---|
| Stopgap events since 2026-11-26 00:00Z, Lagrange | 20 LANDED, 15 RED, 0 REQUEUED-HARNESS; median gate 31 min landed, 28 min red |
| Same, RESHER | 3 LANDED, 15 RED, 6 REQUEUED-HARNESS (exit 137 at the VM ceiling); median gate 70 min landed, 33 min red |
| Cause of 33 RED lines (`trainq.sh redclass`) | Lagrange 16 real, 1 flaky; RESHER 15 real, 1 harness |
| Sandbox `timing8`, 8 entries, one red, trains of 3 | before 228 min, after 139 min, 89 min (39 %) saved, 173 gate minutes both ways, 62 minutes with 2 gates, at most 2 at once |
| Sandbox tests | `harness/tp.sh` p1 to p4 (64 checks) and `harness/lg.sh` lg1 to lg6 (15 checks), suite green |
| Void gates | 15 red of 35 Lagrange trains, about 43 in 100 pipelined gates |

The events are copied in `~dev1/lanes/trainpipe-1127-work/evcopy`. The stopgap's behaviours are the reference
implementation: `TRAINQ_PIPE`, `TRAINQ_HALVES`, `TRAINQ_GUARD`, `TRAINQ_REDCLASS`, `TRAIN_BASE_SHA` in `lgtrain-next.sh`.

## Decisions Log

None yet.
