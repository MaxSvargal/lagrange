## Why

The test duration store keeps raw wall times, so a file that ran on a host
at a load of 60 is remembered as several times slower than it is, and
every prediction built on it is wrong in proportion. The dev1 `affected`
step of `939c62e1` (2026-11-16) predicted 97 items and 77,035 s of work
for a suite that the clean run `7ae68a9f` predicted at 5,947 s; `e0c8f1dd`
predicted 1,577,538 s. The Mac store's top files (`loop_host_prepush_test`
552 s, `githooks_commit_gate_test` 514 s, `loop_host_checkouts_test`
482 s) are two to three times their dev1 times (189, -, 151 s). The
per-directory ratio of `testing/FR-1244` and the bound of
`testing/FR-1303` both learn from the same inflated samples, so they
cannot correct it. Wrong predictions mis-size the items, print a
meaningless "about N s of wall time", and order the queue
(`start-the-long-poles-first`) on noise. Evidence: design.md.

## What Changes

- **Each sample carries the host's load (`testing/FR-1361`).** A file's,
  a lane's and a prediction row's time is stored with the load factor at
  its end (the one-minute load over the seat's CPUs, at least 1), and the
  store's typical time is the median of the times divided by their
  factors. Once a row holds a factored sample its unfactored samples are
  ignored, so the poisoned rows of today clear on the next run.
- **The plan is printed at today's load (`testing/FR-1362`).** The step's
  start line gives its predicted wall at the current load factor and
  names the factor; the ratio of `testing/FR-1244` compares the lane's
  actual time divided by its factor with its prediction.
- **The store says what it holds (`testing/FR-1364`).** `mix
  gatehouse.durations` prints each row's typical time, its raw median and
  the median factor of its samples, and `--loaded` lists the rows whose
  every sample was taken above a factor of 2.

## Non-Goals

- Admission and how many lanes start (`testing/FR-1242`,
  `testing/FR-1305`, the seat admission on `draft/rules-gates`).
- The heavy-run duration history of `Gatehouse.HeavyRun.Seat`, which
  routes whole runs (`route-heavy-runs-to-the-seat-that-finishes-first`);
  a later change can read the same factor there.
- Measuring CPU time per test file instead of wall time; the factor is a
  first-order correction that needs no new probe in the test VM.
- Any test assertion on time (`judge-tests-by-work-not-host-speed`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1361`, `testing/FR-1362` and `testing/FR-1364`
  (added). They extend `testing/FR-1244` and `testing/FR-1303` of
  unarchived changes without modifying them.

## Impact

- gatehouse: `Gatehouse.Tests.Store` (sample shape, typical time),
  `Gatehouse.Tests.Recorder` (factor at a file's end),
  `Gatehouse.Tests.Lanes` and `Gatehouse.Tests.Prediction` (lane rows,
  ratio, start line), `Mix.Tasks.Gatehouse.Durations` (columns,
  `--loaded`). The factor is read through `Gatehouse.HeavyRun.Seat.load/0`
  and `cpus/0`.
- No product edit; the store format stays readable by the old code (an
  unknown sample is skipped).

## Metric

- Predicted work of a full dev1 `affected` step against its measured CPU
  work (`CPU over wall` times wall): `939c62e1` predicted 77,035 s
  for about 2.8 x 3,307 = 9,260 s; target within a factor of 2 on the next
  three full runs, whatever their load.
- Saving ESTIMATED: 0 s on a clean run; on a run whose store was poisoned,
  right-sized items and a correct pole order recover part of the gap
  between `939c62e1` (3,307 s) and `7ae68a9f` (1,573 s), the rest being
  admission on a loaded seat. E: 300 to 900 s on such runs, 3 of the 29
  dev1 full runs since 2026-11-15 (p90 3,702 s against a median of
  1,316 s).
- Falsified if, after the change, a full run's predicted work is more than
  twice its measured CPU work.
