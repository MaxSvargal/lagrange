## Why

Heavy runs on a shared host are chained and waited on by hand. The failure
catalog of 2026-11-13 counts, from 2026-11-05 to 11-13, 6 load incidents,
68 hand-written `systemd-run` chains in 14 sessions, 143 waits on an exit
file, 704 until-sleep loops and 43 refused `sleep` calls (kind 1). On
2026-11-13 a RESHER prepush failed with six timeouts at load 63 while
rehearsals ran beside it (decision row 714), and its rerun was queued by a
hand unit "after-batch-pp".

`Gatehouse.HeavyRun.hold/3` (`testing/FR-935`) holds a loopback port as a
seat and retries every second: it is not first-come first-served, a waiter
has no id, the timeout counts the wait, and nothing can say "run this after
that". `take-heavy-run-turns-across-a-hosts-products` (`testing/FR-1231`)
adds a host-wide seat; it keeps the same retry and has no queue either.

## What Changes

- **Enqueue returns a run id; admission is FIFO** (`testing/FR-1239`).
  `mix gatehouse.heavy enqueue [--after ID] [--timeout MIN] -- CMD...`
  prints an id at once. Runs are admitted in order of enqueue as seats free
  up; `--after ID` admits a run only after run ID ended.
- **Wait and status by id** (`testing/FR-1240`). `mix gatehouse.heavy wait
  ID [--deadline MIN]` blocks until run ID ends and exits with its code,
  printing its log tail; `status` lists the holders, the queue in order and
  each run's wait and run time. A run's timeout counts from its admission.
- **The queue survives a reboot and a dead holder** (`testing/FR-1241`).
  Queued runs stay queued across a reboot, a run that was running is ended
  `lost`, and a seat whose holder died frees at once.
- **The prepush start queues and returns an id** (`deployment/FR-386`,
  amended 2026-11-14). When every seat is busy `lagrange-prepush` enqueues
  and prints `queued ID` instead of refusing; `--wait ID` works on a queued
  id; a newer sha of the same branch supersedes a queued older one (exit
  130), as `deployment/FR-318` does for a running one. On 2026-11-14 the
  refusal "all 2 seats of dev1 are busy" made the orchestrator wake, wait
  and resubmit by hand.

## Non-Goals

- The number of seats. `GATEHOUSE_HEAVY_RUNS` and the host seat of
  `testing/FR-1231` stay as they are; this change orders the waiters.
- Scheduling by cost; that is `schedule-gate-work-by-measured-cost`.
- Product prepush seats; draft `prove-and-stage-a-products-main-on-the-platform`
  puts them in this queue.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1239` to `FR-1241`.
- `deployment`: `deployment/FR-386` (added; turns the refusal of
  `deployment/FR-317` into a queue entry).

## Metric

- Prepush starts refused with "all N seats ... are busy" (count of that line
  in the `lagrange-prepush` log per day): at least 1 on 2026-11-14
  (land/1114h, resubmitted by hand); target 0, falsified by one occurrence
  after this lands (`deployment/FR-386/S1`).

## Impact

- gatehouse: `Gatehouse.HeavyRun` (a ticket queue in front of the seats)
  and `mix gatehouse.heavy` (`enqueue`, `wait`, `status`, `cancel`); the
  existing `mix gatehouse.heavy -- CMD` becomes enqueue plus wait.
- lagrange_host: `lagrange-prepush` enqueues instead of refusing when every
  seat is busy, and its `--wait` becomes `mix gatehouse.heavy wait`.
- Depends on `take-heavy-run-turns-across-a-hosts-products`.
