## Why

On 2026-11-21 dev1 held ten failed `lagrange-*` units, the oldest from
2026-11-18. Read on the host (`systemctl --user show`):

| unit | exit | meaning |
|---|---|---|
| lagrange-answer-193b, -21a3cada, -f7ca412d | 10 | waiting |
| lagrange-answer-8e4b99c8, lagrange-loop-85c1f2f7 | 12 | stalled |
| lagrange-loop-rerun-194 | 16 | refused |
| lagrange-loop-rerun-197 | 10 | waiting |
| lagrange-answer-34ca13bf, lagrange-loop-f7b87c9b, lagrange-loop-r11a | 1 | crashed or stopped |

Every one has `CollectMode=inactive`: they were started by hand with
`systemd-run` and no `--collect`, unlike the watch's own units
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1819`). Seven of ten
ended with an ordinary outcome code
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:77`), which systemd
counts as failed, and the daily status counts them as failed units
(`packages/lagrange_loop/lib/lagrange/loop/status.ex:153`). So the figure
mixes normal parks with real crashes, and nothing clears them.

## What Changes

- **One supported way to start a run or an answer in a unit
  (`coding-loop/FR-662`).** `mix lagrange.loop run|answer ... --unit`
  starts it as the watch does: `--collect`, `SuccessExitStatus=10 12 16`,
  the reap `ExecStopPost`. The watch's own units get
  `SuccessExitStatus` too.
- **The watch collects ended units.** Each tick it lists failed
  `lagrange-loop-*`, `lagrange-answer-*` and `lagrange-prepush-*` units
  with no live process, records each with its exit code, its outcome
  name and its run, and runs `systemctl --user reset-failed` on it. A
  unit with exit 1 or 20 is recorded as a crash first.
- **Status counts real failures only.** "failed units" counts exits
  other than the outcome codes; the parks stay in the parked count.

## Non-Goals

- Restarting the runs: a waiting or stalled run is the watch's to resume
  by its existing rules (`free-the-slots-parked-loops-hold`).
- Killing a stray child: the leftover `sleep` of lagrange-loop-f7b87c9b
  is reaped by the existing reap.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-watch`: `coding-loop/FR-662` (added).

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: `unit/4` properties, the collection pass.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: `--unit`.
- `packages/lagrange_loop/lib/lagrange/loop/status.ex`: the failed-unit count.

## Metric

`failed_loop_units_held`, lower: failed `lagrange-*` units on a loop host
older than one watch tick. Falsified if, a day after landing, any unit
with an outcome code is listed as failed.
