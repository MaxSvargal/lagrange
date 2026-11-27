## Why

On 2026-11-27 at 02:59Z the trainq events log wrote `LANDED train71-1127 main=52a94f57d785` while the mirror's `main` stood at `9866de6cc` after the approval commits of the train (platform ask A3 of lane asks-1127; the log is on the lander host, outside this repository). The `main=` value was the tip the push produced, not the tree the gate judged, so (see `openspec/changes/keep-one-train-in-flight/specs/landing/spec.md:94`, where the approvals follow the gate) a reader cannot tell from the event whether the landed tree is the gated one, nor find the tip main holds now.

`openspec/changes/keep-one-train-in-flight/specs/landing/spec.md` (`coding-loop/FR-850`, `coding-loop/FR-852`) says a train approves and rehearses on the merged branch, which moves the tip after the gate.

## What Changes

- **A LANDED event names three things (`coding-loop/FR-1575`).** `gated=` the tree hash the gate passed, `pushed=` the commit pushed to `main`, and `main=` the mirror's `main` tip read after the push (`git ls-remote`). The event is written after that read.
- **A mismatch is said.** When the pushed commit's tree is not the gated tree plus the train's own approval commits, the event carries `drift=` naming the paths that differ.

## Non-Goals

- The gate, the approvals and the push: unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-1575` (added); it extends `coding-loop/FR-850`.

## Metric

- LANDED events whose `main=` is not the mirror's tip at the event: 1 of 1 read on 2026-11-27 (train71). Target 0.

## Impact

- The lander's event writer (trainq on the lander host today; `Gatehouse.OpenSpec.Land` once the verbs move into the land queue, `openspec/changes/carry-the-train-bridges-verbs-into-the-land-queue`).
