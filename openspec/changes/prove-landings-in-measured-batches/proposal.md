## Why

The heavy proof is the scarce resource on a loop host, and today the
landing path spends it twice per lane and spends most of it on runs that
end red late.

MEASURED 2026-11-15 on host dev1, the last 40 runs of
`/usr/local/bin/lagrange-prepush`:

| Measure | Value |
|---|---|
| Green runs | 14 of 40 (35%), mean 34 min |
| Reds that end in 1 to 8 min | 12 |
| Reds that run 47 to 136 min | 9, about 775 of about 1360 seat-minutes (57%) |
| Host load | 70 to 100 on 16 cores (CPU-bound) |
| Serial stopgap queue | 14 lanes, about 8 hours to drain |

Three causes, each visible in the existing changes:

- **A green lane pays two full runs.** Each lane is proven alone by its
  own prepush, then proven again inside the land batch on `main`
  (`coding-loop/FR-155` lands FIFO, one entry per finish gate; `testing/FR-1221`
  batches but takes its inputs from lanes already proven alone).
- **A red is found late and costs a whole seat.** The 9 long reds are
  runs that got a heavy seat first and failed after 47 to 136 minutes.
  Nothing makes a lane pass the fast checks before it takes the seat.
- **More seats do not help.** The host is CPU-bound, so a third seat
  only slows the other two (`bind-prepush-seats-and-supersede-older-proofs`).
  The lever is fewer heavy runs per landed lane, not more parallel ones.

Merge-queue practice answers each: bors "not rocket science" and the
GitHub merge queue test the candidate merge, not the branch; Zuul's gate
pipeline runs cheap jobs before expensive ones and batches speculative
heads; both bisect a red batch.

The launcher that spends the proof is installed by `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/prepush.yml:1`.

## What Changes

All six requirements extend the lander of `coding-loop/FR-155`.

- **Test what lands** (`FR-454`). The queue proves the candidate merge onto
  the current base. A lane that is enqueued gets no solo heavy run of its
  own; its proof is the queue's run on the merge tree, recorded as a tree
  verdict (`testing/FR-1217`).
- **A cheap tier first** (`FR-455`). Every entry runs the declared fast
  checks (format, compile with warnings as errors, `openspec` check,
  contract and read-only gates) in parallel on the light slots, before it
  may take a heavy seat. A red returns the entry at once.
- **Batch with bisection** (`FR-456`). Entries that passed the cheap tier
  land K at a time on one heavy run; on red the queue bisects, returns
  the culprit and lands the rest.
- **Adaptive batch size** (`FR-457`). K is chosen from the measured red
  rate of entries that reached the heavy tier, by a stated cost formula:
  K=1 while that rate is at or above 0.3, up to 8 as it falls.
- **Supersede** (`FR-458`). A newer sha of the same lane replaces its
  queued entry in place and drops its stale cheap-tier result.
- **Priority** (`FR-459`). An entry that other queued entries depend on, or
  that fixes the gate itself, goes first; a passed-over entry is aged up.

## Non-Goals

- More heavy seats or speculative parallel heavy runs. The host is
  CPU-bound; only the cheap tier overlaps a heavy run.
- Changing what any gate step checks, or `mix lagrange.land`'s push
  and conflict packing (`coding-loop/FR-357` to `FR-359`); this change
  reuses the forecast as the lander's packing input.
- Landing across machines, or pushing. The lander lands to the local base
  as `coding-loop/FR-155` says.
- Raising the red-block rule of `gates/FR-011`; the lander keeps it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `FR-454` to `FR-459`; extends `coding-loop/FR-155`.
  `testing/FR-1221`'s batch size sentence (red rate of the last 50 graded
  `handback` verdicts) is superseded for the lander by `FR-457`; see the
  design, "Relation to approved text".

## Metric

Baseline MEASURED 2026-11-15 on dev1, last 40 `lagrange-prepush` runs.

| Metric | Baseline | Target |
|---|---|---|
| Seat-minutes per landed lane | about 97 (about 1360 seat-minutes over 14 greens) | at most 45 |
| Full runs per landed lane | about 2 (solo run, then batch run) | at most 1.2 |
| Share of seat time on late reds (red after 20 min or more) | 57% (9 reds, about 775 of about 1360) | at most 20% |
| Reds that end in under 8 min | 12 of 40 | stay, and cost no heavy seat |

Each is read from `mix gatehouse.land stats` (`FR-457`). A re-measure task
after landing records `MEASURED <date>` in `docs/agents/measurements.md`.
Falsified when full runs per landed lane stay above 1.5 over 20 landed
lanes, or the late-red share stays above 40%.

## Impact

- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.Land` (proof of the
  merge, cheap tier, batch, size, supersede, order) and `mix
  gatehouse.land stats`.
- `packages/lagrange_host`: `lagrange-prepush` for a branch of a queued
  entry points at the queue instead of starting a solo run.
- `.gatehouse.exs`: a `cheap:` list per product, defaulting to the
  read-only steps of `testing/FR-1115` to `FR-1117`.
- Skills: `lagrange-orchestrator/references/lanes.md` stops asking for a
  solo prepush before enqueue.

## Consumers

- RESHER and Axonn land through the same lander. Cost: a `cheap:` list in
  each `.gatehouse.exs` (default works). Escape hatch: `enqueue --solo`
  keeps the lane's own full run for a lane the person wants proven alone.

## Risks and decided questions

Open questions are in design.md; none is decided here.
