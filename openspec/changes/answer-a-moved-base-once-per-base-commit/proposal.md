## Why

The runner's settle step answers a base-conflict ask with a merge
(`coding-loop/FR-1929`) every time the ask comes back, with no count. When
the merge turn does nothing, the same run asks again within seconds and is
answered again, for as long as its loop lives. `coding-loop/FR-470` already
says the runner's own merge is tried once per base commit; the settle path
(`packages/lagrange_loop/lib/lagrange/loop/settle.ex:147`) has no such
bound (counts in `## Evidence`).

## Evidence

Read by lane loopanalysis-1202 on 2026-12-02 from `lagrange_loop_dev1`
(`events` of kind `settled`, `turn`, `verdict`, `delivery_failed`) and the
answer units' journals. Not a timed measurement:

- RESHER run c4acb518 (change 152-derive-screens-from-declarations, task
  2.3) was answered "merge origin/green ... (runner settle base_conflict)"
  492 times from 2026-12-01 17:18Z to 2026-12-02 05:46Z, about every
  90 s; each answer ran a resumed turn with 0 output tokens, and each
  verdict asked again about the same paths
  (`test/resher/binary_growth_formatter_test.exs`, ...). It ended only
  when the watch superseded its loop.
- RESHER run 7436d21f (change 15-build-print-forms-engine, task 2.4):
  486 `base_conflict` settles, 49 `delivery_failed` events from
  2026-12-01 15:13Z to 2026-12-02 05:52Z, among them "restore
  refs/loop/7436d21f/2.4: Your local changes ... would be overwritten by
  merge" and "Unit lagrange-answer-7436d21f.service was already loaded".
- Runs 1a59d4d3 and 4daf0d04: 13 and 7 settles the same way.
- RESHER `base_conflict` events: 548 on 2026-12-01 and 447 on
  2026-12-02; `settled` events 660 and 456. The two loops held two pool
  slots and the build lock of the RESHER checkout for about 14 hours.
- Mechanism: `base_moved/4`
  (`packages/lagrange_loop/lib/lagrange/loop/settle.ex:137`) answers
  under `base_moved: :merge` at
  `packages/lagrange_loop/lib/lagrange/loop/settle.ex:147` with no call
  of `tries/3` (`packages/lagrange_loop/lib/lagrange/loop/settle.ex:419`),
  while the derived-files clause above it and `harness/3` both bound
  their retries.

## What Changes

- **`coding-loop/FR-2049`: a moved base is answered once per base
  commit.** The settle step records the base commit on each
  `base_conflict` answer. A base-conflict ask of a task whose answer on
  the same base commit already ran is not answered again: the run keeps
  its ask, one alert names the change, the task, the base commit, the
  paths and the outcome of the answered turn, and the next answer waits
  for a new base commit or a person's answer. A new base commit allows
  one more answer.

## Non-Goals

- Why the merge turn did nothing: `coding-loop/FR-1988` (draft
  `call-an-empty-resumed-turn-a-harness-fault`) names the empty turn.
- The runner's own standing merge (`coding-loop/FR-470`), already keyed
  by change and base commit.
- Delivery failures of a dirty slot: lane hungrun-1202.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2049` (added).

## Metric

- Most `base_conflict` settles of one task on one base commit in a day:
  492 (run c4acb518, 2026-12-01 to 2026-12-02). Target 1.
- Probe: a read of the loop store's `settled` events of class
  `base_conflict` for the last 24 h, grouped by change, task and base
  commit, finds no group over 1 (exit 0, read-only).
- Owner: orchestrator.

## Impact

- `packages/lagrange_loop`, app `lagrange_loop`: `Lagrange.Loop.Settle`
  (`base_moved/4` reads the count by base commit, records the commit, and
  opens the alert through the existing inbox path).
- No resource, attribute or migration: the commit rides in the `settled`
  event's data.
