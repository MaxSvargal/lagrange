## ADDED Requirements

### Requirement: `testing/FR-1518` - a whole-suite run takes a turn in the host's heavy queue before its test lanes start

A test selection that reaches at least `heavy: [whole_suite_share:]` (default
0.8) of a product's test files, and every `prepush`, SHALL take a ticket of
kind `suite` in the host's heavy queue before `Gatehouse.Tests.Lanes.run/3`
starts its lanes, and release it when the lanes end. The queue SHALL admit
whole-suite tickets, across every product of the host, at most
`GATEHOUSE_HOST_HEAVY_RUNS` at once, in arrival order and under the rules of
`testing/FR-1239` to `testing/FR-1241`, `testing/FR-1348` and `testing/FR-1408`.
The steps of the gate before the lanes SHALL NOT wait for the ticket. A
selection under the share SHALL start its lanes with no ticket.

#### Scenario: two whole suites run one after the other {#testing/FR-1518/S1}
- **GIVEN** a host of 32 cores with `GATEHOUSE_HOST_HEAVY_RUNS=1` and two products, each selecting every test file
- **WHEN** both gates reach their lanes in the same second
- **THEN** one holds the `suite` ticket and runs its lanes, the other prints its place and starts no lane until the first ends, and the second starts within one poll of the first's release

#### Scenario: a small selection never queues {#testing/FR-1518/S2}
- **GIVEN** the host of S1 with a whole suite holding the ticket, and a gate whose selection is 3 of 400 files
- **WHEN** that gate reaches its lanes
- **THEN** it starts them at once and takes no ticket

#### Scenario: the cheap stage does not wait {#testing/FR-1518/S3}
- **GIVEN** the host of S1 with a whole suite holding the ticket
- **WHEN** a second whole-suite gate starts
- **THEN** its steps before the lanes (format, compile) finish while its ticket is still queued

### Requirement: `testing/FR-1519` - a queued run says its place and an estimate

A run that queues SHALL print on stderr `heavy run ID: place P of Q, estimate
S s` when it queues and each time P changes, at most once every 30 s, and
`mix gatehouse.heavy status ID` SHALL print the same line for a queued run. S
SHALL be `Gatehouse.HeavyRun.Route.finish/4` for the run on its seat; with no
duration for its kind the line SHALL read `estimate unknown`, never a figure
without a source. A run that is running or ended SHALL print no place line.

#### Scenario: the place falls as the queue drains {#testing/FR-1519/S1}
- **GIVEN** a seat held by one run and three queued tickets, with a recorded duration of 600 s for their kind
- **WHEN** the third ticket queues, and then the holder ends
- **THEN** it prints `place 3 of 3, estimate` with the held run's remaining time plus 1200 s, and after the release `place 2 of 2`

#### Scenario: an unmeasured kind has no estimate {#testing/FR-1519/S2}
- **GIVEN** a queue with no duration history for the kind
- **WHEN** a run queues behind a holder
- **THEN** the line reads `place 1 of 1, estimate unknown`

#### Scenario: status prints the same line {#testing/FR-1519/S3}
- **GIVEN** a queued run of S1
- **WHEN** `mix gatehouse.heavy status ID` runs
- **THEN** its output holds the line of the queue's own note for that id

### Requirement: `testing/FR-1520` - a gatehouse test with a timing bound widens it by the host's real load or is excluded

`packages/gatehouse/test/support/load_bound.exs` SHALL read the machine's
`/proc/loadavg`, not the `:loadavg` override of the test helper, and give a
factor: the larger of the one and five minute figures per logical CPU, held
from 1 to 8, and 1 when the figure cannot be read. `LoadBound.widen/1` SHALL
return a bound times the factor, rounded up. At a factor of 4 or more the
test helper SHALL exclude the tag `:timing` and print `timing tests skipped:
load L on N CPUs`. A test that asserts a bound on a duration SHALL use
`widen/1` or carry the tag. At factor 1 every bound SHALL be the number as
written.

#### Scenario: a loaded host widens the bound {#testing/FR-1520/S1}
- **GIVEN** a fake loadavg file reading 64 on 32 CPUs
- **WHEN** `LoadBound.widen(200)` runs
- **THEN** it returns 400

#### Scenario: an idle or unreadable host keeps the bound {#testing/FR-1520/S2}
- **GIVEN** a loadavg file reading 3 on 32 CPUs, and then no file
- **WHEN** `LoadBound.widen(200)` runs for each
- **THEN** both return 200

#### Scenario: a very loaded host excludes the timing tests {#testing/FR-1520/S3}
- **GIVEN** a loadavg file reading 160 on 32 CPUs
- **WHEN** the helper configures ExUnit
- **THEN** the tag `:timing` is excluded and the line `timing tests skipped: load 160.0 on 32 CPUs` is printed once
