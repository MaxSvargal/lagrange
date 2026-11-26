## Why

The loop's land path learns a landing conflicts or is red only when a
train is formed and graded. `Lagrange.Loop.Train.intake/4` queues a
head (`packages/lagrange_loop/lib/lagrange/loop/train.ex:80`) and
`Gatehouse.OpenSpec.Land.enqueue/3`
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:43`) only
records it; the merge, the cheap stage and the rehearsal run later, in
the train (`packages/lagrange_loop/lib/lagrange/loop/land.ex:84`). On
2026-11-26 the queue held 17 to 18 waiting entries, and trains 49, 52,
56 and 57 bisected and 46, 51 and 58 held a lane red at train time. Six
lanes were moved aside for conflicts only when a train tried them
(design.md, `## Evidence`). Each late red costs a train of about 25 to
70 minutes, and the check host idled meanwhile.

## What Changes

- **`coding-loop/FR-970`:** when an entry is queued, the lander starts its
  pre-gate on a free check-host seat. The pre-gate is a merge of the
  entry onto the base and onto each earlier queued entry, the cheap
  stage, and the rehearsal set the entry's diff computes. Its result is
  written on the entry: `pregate: ok`, `pregate: conflict WITH FILES` or
  `pregate: red STEP`. The pre-gate runs again when the base moves past
  the commit it checked.
- **`coding-loop/FR-971`:** with no seat under its ceiling, the pre-gate
  waits for one (a seat's exit 75 is a wait). It never marks the entry
  red. A train forms from entries whose pre-gate is `ok` first, and
  takes a `conflict` or `red` entry only alone.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-970` and `coding-loop/FR-971` add a queue-time check
  to the land queue of `land-every-lane-through-one-queue` (`coding-loop/FR-155`).

## Non-Goals

- The orchestrator's trainq scripts: this is the loop's own land path.
- Folding conflicting entries into one wave: draft
  `fold-a-long-landing-queue-into-one-merge-wave` (lane wavedraft-1126).
- What the lane gate itself runs: lane archdrafts-1126 drafts "lane gate
  runs the train's cheap stage" and load-aware admission.
- Warm builds of a seat: `seed-each-lane-gate-seat-from-a-warm-build-of-main`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Train` starts a pre-gate per
  queued entry and forms trains by it.
- `packages/gatehouse_openspec`: the queue entry gains a `pregate` field.
- `packages/gatehouse`: the pre-gate goes to a seat through
  `Gatehouse.HeavyRun.Remote` (`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:37`).
