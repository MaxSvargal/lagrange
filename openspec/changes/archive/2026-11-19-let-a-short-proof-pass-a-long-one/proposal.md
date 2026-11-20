## Why

On dev1 (2026-11-16) a RESHER prepush that ran for 113 s waited about
40 minutes for a host seat, behind Lagrange prepush runs of 100 minutes
and more. The host bound (`testing/FR-1231`) and the queue order
(`testing/FR-1239`) treat a two-minute run like a two-hour one, so the
product with the short proof pays the long product's wall time (design.md, Evidence).

## What Changes

- **A run has a predicted length.** A heavy run's predicted wall time is
  the median of the last 5 ended runs of the same product and command on
  this host (`testing/FR-1314`).
- **Short runs get a seat of their own.** When the host declares
  `GATEHOUSE_HOST_SHORT_RUNS`, a run predicted under the short threshold
  (600 s by default) that finds every host seat busy takes a short seat
  instead of waiting; a run predicted long, or with no prediction, never
  does (`testing/FR-1315`).
- **The role sets it.** The `loop_host` role passes the short seat count
  and threshold beside `GATEHOUSE_HOST_HEAVY_RUNS`.

## Non-Goals

- Preempting or pausing a long run.
- The order among long runs (`testing/FR-1239`) or among a product's own
  seats (`PREPUSH_SEATS`).
- Memory and CPU limits: the prepush slices keep theirs.
- Making the long run shorter (the other gate-speed changes).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None: `testing/FR-1314` and `testing/FR-1315` are withdrawn (SCR-001, accepted 2026-11-17); `run-the-cheap-stage-before-a-seat-wait` replaces them.

## Metric

- Host-seat wait of a prepush predicted under 600 s while long runs hold
  every host seat: about 40 minutes for the RESHER run on 2026-11-16;
  target under 30 s. ESTIMATE, not measured: about 40 minutes of waiting
  saved for each short run that arrives behind two long ones. Falsified
  by a ticket of a run predicted short whose wait event shows it waited
  for a host seat while a short seat was free (`testing/FR-1315/S1`).

## Impact

- gatehouse: `Gatehouse.HeavyRun` and `Gatehouse.HeavyRun.Records`
  (short seats beside host seats), `Gatehouse.HeavyRun.Queue` and its
  tickets (the prediction from ended tickets).
- lagrange_host: `roles/loop_host` (`tasks/heavy_queue.yml` and
  `defaults/main.yml`, two variables beside
  `lagrange_loop_host_heavy_runs`).
- Depends on `take-heavy-run-turns-across-a-hosts-products`
  (`testing/FR-1231` host seats).
