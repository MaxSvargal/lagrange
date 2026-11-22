## ADDED Requirements

### Requirement: `testing/FR-1484` — a test run reads the host load once

`LagrangeTestKit.Load.factor/0` SHALL return the run's factor: the larger of the host's 1 and 5 minute load averages divided by the host's logical CPUs, at least 1.0 and at most 8.0, rounded to two places. It SHALL read the load from `/proc/loadavg` on Linux and from `sysctl -n vm.loadavg` on macOS, and the CPUs from the VM's logical processors, not its schedulers. A load or CPU count it cannot read SHALL give 1.0. The factor SHALL be read at the run's first call and kept for the rest of the run.

#### Scenario: the factor is load per CPU within its bounds {#testing/FR-1484/S1}
- **GIVEN** a load of 48.0, 4.0 or 400.0 on 16 CPUs, or no load
- **WHEN** the factor is computed
- **THEN** it is 3.0, 1.0, 8.0 and 1.0

#### Scenario: the load is the larger of the 1 and 5 minute averages {#testing/FR-1484/S2}
- **GIVEN** the Linux text `41.83 48.81 48.15 12/3400 99` and the macOS text `{ 74.91 59.24 49.71 }`
- **WHEN** each is read
- **THEN** the load is 48.81 and 74.91, and a text without two numbers gives no load

#### Scenario: the host reading is bounded and names its source {#testing/FR-1484/S3}
- **GIVEN** the host the run is on
- **WHEN** the run reads its load and CPUs
- **THEN** the factor is from 1.0 to 8.0, the CPUs are a positive count, and the factor is the one the load and CPUs give

#### Scenario: the factor is kept for the run {#testing/FR-1484/S4}
- **GIVEN** a run that has read its factor
- **WHEN** it reads it again
- **THEN** it gets the same factor

### Requirement: `testing/FR-1485` — the kit scales a run's ExUnit and repo waits

`LagrangeTestKit.Load.exunit/1` SHALL return the given ExUnit options with `:timeout` and `:assert_receive_timeout` multiplied by the run's factor, each from ExUnit's default (60 000 ms, 100 ms) when absent, and every other option unchanged, `:refute_receive_timeout` among them. `LagrangeTestKit.Load.repo/1` SHALL do the same for a repo's `:timeout`, `:connect_timeout`, `:queue_target`, `:queue_interval` and `:ownership_timeout` (defaults 15 000, 5 000, 50, 1 000 and 120 000 ms). `:infinity` SHALL stay `:infinity`. At factor 1.0 both SHALL return the given waits as written. `LagrangeTestKit.start/1` SHALL pass its ExUnit options through `Load.exunit/1`, and when the factor is over 1.0 SHALL print one line naming the factor and the load and CPUs it came from.

#### Scenario: ExUnit waits are scaled and the refute wait is kept {#testing/FR-1485/S1}
- **GIVEN** `timeout: 180_000, refute_receive_timeout: 100, max_cases: 4` at factor 2.5
- **WHEN** `Load.exunit/1` scales them
- **THEN** `timeout` is 450 000, `assert_receive_timeout` is 250, `refute_receive_timeout` is 100 and `max_cases` is 4

#### Scenario: repo waits are scaled and the pool size is kept {#testing/FR-1485/S2}
- **GIVEN** `queue_target: 2_000, queue_interval: 10_000, pool_size: 10` at factor 2.0
- **WHEN** `Load.repo/1` scales them
- **THEN** `queue_target` is 4 000, `queue_interval` 20 000, `timeout` 30 000, `connect_timeout` 10 000, `ownership_timeout` 240 000 and `pool_size` 10

#### Scenario: an idle host keeps every wait {#testing/FR-1485/S3}
- **GIVEN** `timeout: 180_000, assert_receive_timeout: 500` at factor 1.0
- **WHEN** `Load.exunit/1` scales them
- **THEN** it returns them as written, in their order

#### Scenario: the run says its factor {#testing/FR-1485/S4}
- **GIVEN** a factor of 3.0 from a load of 48.0 on 16 CPUs
- **WHEN** the run line is written
- **THEN** it reads `test waits x3.0 (load 48.0 on 16 CPUs)`, and a reading with no load says `(no load reading)`

### Requirement: `testing/FR-1486` — the kit's default waits follow the factor

The default deadline of `LagrangeTestKit.Within.until/2` (1 000 ms) and of `LagrangeTestKit.Owner.allow/3` (15 000 ms), and the watchdog's default silence ceiling (900 000 ms, 1 800 000 ms with `:integration_cli`), SHALL be multiplied by the run's factor. A `timeout:` the caller gives and a `LAGRANGE_TEST_SILENCE_MS` value SHALL be kept as given.

#### Scenario: Within waits its default times the factor {#testing/FR-1486/S1}
- **GIVEN** a run at factor 4.0 and a state that never comes
- **WHEN** `Within.until/2` waits for it with no `timeout:`, then with `timeout: 300`
- **THEN** it fails after 4 000 ms, then after 300 ms

#### Scenario: the watchdog ceiling stays above the scaled test timeout {#testing/FR-1486/S2}
- **GIVEN** a run at factor 4.0 without `:integration_cli`
- **WHEN** the watchdog takes its default ceiling
- **THEN** it is 3 600 000 ms, above the 720 000 ms a 180 000 ms test timeout scales to
