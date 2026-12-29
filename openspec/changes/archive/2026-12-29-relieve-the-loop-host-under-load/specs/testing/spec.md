## ADDED Requirements

### Requirement: `testing/FR-9163` - a queued heavy run has a wall time

A heavy run whose enqueuer gives no timeout SHALL get the wall time
`heavy: [wall_s:]` of the root's `.gatehouse.exs`, 14400 seconds when unset,
counted from its admission; `nil` SHALL leave it unbounded. A run at its
wall time SHALL end as one at its enqueuer's timeout: the run and every
process it started stopped, exit 124, the ticket `timed_out`.

#### Scenario: a busy run ends at its wall time {#testing/FR-9163/S1}
- **GIVEN** `heavy: [wall_s: 3]` and a run that loops on the CPU, with run B queued behind it
- **WHEN** the run is admitted
- **THEN** `wait` on it exits 124 with `the run's timeout passed`, its ticket holds `timeout_ms` 3000 and `timed_out`, and B starts

#### Scenario: an enqueuer's timeout wins, and nil turns the wall off {#testing/FR-9163/S2}
- **GIVEN** no `wall_s`, then `wall_s: nil`
- **WHEN** a run is enqueued with `--timeout 2`, one without, and one under `nil`
- **THEN** their tickets hold `timeout_ms` 120000, 14400000 and none
