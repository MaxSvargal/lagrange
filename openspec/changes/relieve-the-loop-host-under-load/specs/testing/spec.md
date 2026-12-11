## ADDED Requirements

### Requirement: `testing/FR-9162` - a focused run overflows to the next check host

The loop_host role SHALL write every check host of `lagrange_check_hosts`
to `LANE_RUN_HOST`, space-separated, the first the primary.
`lagrange-lane-run` SHALL ask the hosts in that order, each host after the
first with `--fallback`, and SHALL pass the run to the next host when one
answers 75 or 255. It SHALL exit with the status of the first host that
answers anything else. When every host answers 75 it SHALL wait and ask the
round again as `testing/FR-1554` sets; when no host answers it SHALL exit 255.

#### Scenario: a busy primary passes the run on as a fallback {#testing/FR-9162/S1}
- **GIVEN** `LANE_RUN_HOST="seat second"` and a stub seat that answers 75 and then 0
- **WHEN** `lagrange-lane-run p test:packages/p/test/a_test.exs` runs
- **THEN** it asks `seat`, then `second` with `--fallback`, exits 0 and no `mix` stub ran

#### Scenario: a primary that takes the run is the only one asked {#testing/FR-9162/S2}
- **GIVEN** the hosts of S1 and a stub seat that answers 2
- **WHEN** it runs
- **THEN** it exits 2 after one ask, of `seat`

#### Scenario: every host busy is waited on, none answering is refused {#testing/FR-9162/S3}
- **GIVEN** the hosts of S1
- **WHEN** it runs with `--wait 0` against a seat that always answers 75, then with `--wait 60` against one that always answers 255
- **THEN** the first exits 75 after asking both hosts, and the second exits 255 after asking both, naming them

#### Scenario: the role writes every check host in order {#testing/FR-9162/S4}
- **GIVEN** check hosts `gate@178.0.0.1` and `gate@130.0.0.1`
- **WHEN** `lane-run.env.j2` is rendered
- **THEN** it holds `LANE_RUN_HOST="gate@178.0.0.1 gate@130.0.0.1"`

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
