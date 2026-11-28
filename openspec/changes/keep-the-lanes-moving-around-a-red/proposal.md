## Why

Two waits in the suites step leave cores idle while lanes have work to
do.

First, a failed lane holds back every lane not yet started
(`testing/FR-1073`). Its failed tests are rerun alone only after every
running lane has ended (`testing/FR-1302`). When they all pass alone, the
held-back lanes start in a second pass
(`packages/gatehouse/lib/gatehouse/tests/lanes.ex:757-776`). Until then the
pool drains and its cores sit idle.

- MEASURED 2026-11-20 on dev1 (read only, the 60 newest
  `~/loops/logs/prepush-*.log`): a second pass ran in 4 runs (`cc96d169`,
  `b3ea9d09`, `da3592af`, `f5bd96f0`), with an estimated 242, 423, 681 and
  302 s of wall, about 1650 s in all. In `cc96d169` the first pass showed
  "[244s] running: 4 lanes; waiting: none; 9 idle cores (8 owed)" while 13
  lanes were held back. The failures behind the four were tests that then
  passed alone 3 times: `operator_permissions_test.exs:67`,
  `package_test_loads_test.exs:55`, five `ops` tests in one lane, and
  `suites_wait_test.exs:202`.

Second, on a small selection most of the step's wall comes before its
first lane runs, and the step does not say where it goes.

- MEASURED 2026-11-20, dev1 `prepush-74a37b01.log`: every static step was
  cached, 87 files were selected and 4 items ran, with 0 s predicted, yet
  `affected` took 588 s. The progress line read "[65s] running: none;
  waiting: 4 lanes; 2 idle cores (5 owed)" and the same at 125 s. The pool
  admits the first lane when none is held (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:2106`), so the lanes
  were waiting on something the line does not name. `a474faba`: 115 files,
  7 items, 24 s predicted, 286 s of wall.

## What Changes

- **A failure that passes alone at once resumes the lanes
  (`testing/FR-1423`).** When a lane fails with named failed tests, the
  runner reruns them alone at once, in a slot, while the running lanes go
  on, and starts no lane in the meantime. If every rerun passes, the
  runner resumes starting lanes in the same pass, with no second pass. If a
  rerun fails, the stop holds as today, and the reruns after the last lane
  ends (`testing/FR-1302`) still decide the verdict.
- **The step names where its time went before the first lane
  (`testing/FR-1424`).** Its report gives the seconds of selection, the
  shared build compile, the lane directory compiles and the wait for the
  first slot. Its progress line names what each waiting lane waits for.
  That makes the 300 s of `74a37b01` attributable before anyone changes
  them.

## Non-Goals

- Which lanes are held back and the order they start in
  (`testing/FR-1073`, `testing/FR-1328`): they stay. This change only lets
  the hold end early.
- Merging small items (`testing/FR-1331`, `run-small-test-items-of-a-directory-in-one-beam`),
  admission by idle cores (`spend-a-gates-wall-time-on-its-idle-cores`) and
  test partitions (lane `speed-partitions-1120`).
- Fixing the pre-start wait itself. `testing/FR-1424` measures it first,
  and the fix is a follow-up once the phase that dominates is known.

## Capabilities

### New Capabilities

### Modified Capabilities

- `testing`: adds `testing/FR-1423` and `testing/FR-1424`.
  `testing/FR-1302` and `testing/FR-1328` live in approved changes not yet
  in `openspec/specs`, so the requirements are ADDED, and this change
  depends on `stop-unstartable-test-lanes-and-compile-each-directory-once`.

## Metric

EXPECTED, from the 4 measured second passes: each second pass starts once
the at-once reruns end, not once the pool has drained. That saves up to the
second pass's wall, about 1650 s per 60 dev1 prepush runs, or about 55 s per
run on average. Task 1.1 measures, for each case, the drain from the first
failure to the second pass. Falsified if, in the first 4 runs after task
2.1 lands whose failures all pass alone, the time from the first failure to
the step's end does not fall by at least half of the drain task 1.1
measured. `testing/FR-1424` has no time metric: it is done when the
phases of 10 dev1 runs add up to within 10 s of the step's time before its
first lane.

## Impact

- `packages/gatehouse`, app `gatehouse`: `Gatehouse.Tests.Lanes`
  (`run/3`, the stop, `retry_failures/5`, the slot pool's pause, the
  progress line and the report).
- `docs/agents/gates.md`: the progress line's new words.
- No Ash resource, no stored data, no host change.
