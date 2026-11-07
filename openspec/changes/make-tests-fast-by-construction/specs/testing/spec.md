## ADDED Requirements

### Requirement: `testing/FR-1098` - the kit's cases run async unless the module says why not

`LagrangeTestKit.DataCase` and `LagrangeTestKit.ConnCase`, and a case
built on them, SHALL default to `async: true` when a module that uses them
passes no `async:`. A module SHALL opt out with `async: false` and a
`reason:` text. A module tagged with a tag in `tests: [serial_tags:]`
SHALL run serially whatever it passes. The hygiene rule `sync_no_reason`
SHALL count the modules that say `async: false` with no `reason:`, as the
row `hygiene_sync_no_reason` of the package's `test.ceiling`, and a diff
that raises the row without a `# change:` tail SHALL fail
(`verification/FR-1093`).

#### Scenario: a module that says nothing {#testing/FR-1098/S1}
- **GIVEN** a test module that uses the kit's data case and passes no `async:`
- **WHEN** ExUnit reads the module's configuration
- **THEN** the module is async

#### Scenario: an opt-out with a reason {#testing/FR-1098/S2}
- **GIVEN** a module that passes `async: false, reason: "writes a fixed path"`
- **WHEN** ExUnit reads it and the hygiene rule scans it
- **THEN** the module is serial and the rule counts nothing for it

#### Scenario: an opt-out with no reason {#testing/FR-1098/S3}
- **GIVEN** a module that passes `async: false` and no `reason:`
- **WHEN** the hygiene rule scans the package
- **THEN** it counts the module, and the row `hygiene_sync_no_reason` is one higher than in a tree without it

#### Scenario: a serial tag wins {#testing/FR-1098/S4}
- **GIVEN** a module with no `async:` that carries `@moduletag :machine_global`
- **WHEN** ExUnit reads it
- **THEN** the module is serial

### Requirement: `testing/FR-1099` - a wait for a state is a deadline, not a sleep

`LagrangeTestKit.Within.until/2` SHALL call a function until it returns a
truthy value and SHALL return that value, calling it again after a short
and growing pause, and SHALL fail when its deadline passes, naming the
label and the last value the function returned. It SHALL use no pause
longer than the time left to the deadline. The hygiene rule `sleep` SHALL
name `Within.until/2` in its hint for a wait on a state that emits no
event. The rule `polls` SHALL NOT match a call to `Within.until/2`.

#### Scenario: a state that is already true {#testing/FR-1099/S1}
- **GIVEN** a function that returns true on its first call
- **WHEN** `Within.until/2` runs it with a deadline of two seconds
- **THEN** it returns that value after one call and no pause

#### Scenario: a state that becomes true {#testing/FR-1099/S2}
- **GIVEN** a function that returns false twice and then `:ready`
- **WHEN** `Within.until/2` runs it with an injected clock and pause
- **THEN** it returns `:ready` after three calls, and the pauses it made grow and total less than the deadline

#### Scenario: a state that never comes {#testing/FR-1099/S3}
- **GIVEN** a function that always returns `{:waiting, 3}` and the label "ready queue"
- **WHEN** the deadline passes on the injected clock
- **THEN** the call fails with a message naming "ready queue" and `{:waiting, 3}`

#### Scenario: the hygiene rules agree {#testing/FR-1099/S4}
- **GIVEN** a test file that calls `Within.until/2` and one that calls `Process.sleep/1`
- **WHEN** the hygiene rules scan both
- **THEN** only the second is flagged, and its hint names `Within.until/2`

### Requirement: `testing/FR-1100` - an expensive fixture is built once per module

`LagrangeTestKit.Fixtures.once/2` SHALL, called in `setup_all`, build a
named fixture once for the module, put it in the context of every test and
run its teardown after the module's last test, whether the tests pass or
not. A builder that raises SHALL fail the module once, naming the fixture,
and no test SHALL run. The hygiene rule `setup_rebuilds` SHALL flag a
`setup` block that takes no context, or ignores it, and calls a function
named in `tests: [fixture_builders:]`, and its hint SHALL name
`Fixtures.once/2`. A fixture SHALL be read-only for the tests, and the
`once/2` documentation SHALL say so.

#### Scenario: one build for four tests {#testing/FR-1100/S1}
- **GIVEN** a module with four tests and a builder that counts its calls
- **WHEN** the module runs
- **THEN** the builder ran once, and each test saw the same fixture

#### Scenario: the teardown runs after a failure {#testing/FR-1100/S2}
- **GIVEN** the module of S1 where the second test fails
- **WHEN** the module ends
- **THEN** the teardown ran exactly once, after the fourth test

#### Scenario: a builder that raises {#testing/FR-1100/S3}
- **GIVEN** a module whose builder raises
- **WHEN** the module runs
- **THEN** the module fails once, the failure names the fixture, and no test ran

#### Scenario: a setup that rebuilds {#testing/FR-1100/S4}
- **GIVEN** a test file whose `setup do ... end` calls a function named in `fixture_builders:`
- **WHEN** the hygiene rule scans it
- **THEN** it is flagged, with a hint naming `Fixtures.once/2`

#### Scenario: a setup that needs the test's context {#testing/FR-1100/S5}
- **GIVEN** a `setup tags do ... end` that calls the same function with `tags.tmp_dir`
- **WHEN** the rule scans it
- **THEN** it is not flagged, because the build depends on the test

### Requirement: `testing/FR-1101` - a heavy tier opens one converged container per module and checks it many times

`LagrangeTestKit.Converged` SHALL open a container from a spec (an `up`,
a `converge`, an `exec` and a `down`, and a runner for each, so a test
can pass a fake), converge it once, and run each check as its own test
against it. It SHALL hold one heavy-run turn from before `up` to after
`down` through a `turn:` function the caller passes, and SHALL put the
milliseconds it waited for the turn in the context as `waited_ms`. A check
that fails SHALL be reported under its own name and SHALL NOT stop the
other checks. A converge that fails SHALL fail the module once and run no
check. The container SHALL be brought down after the last check, even
when a check raises.

#### Scenario: four checks, one container {#testing/FR-1101/S1}
- **GIVEN** a fake runner and a module with four checks
- **WHEN** the module runs
- **THEN** the runner saw one `up`, one `converge`, four `exec` calls and one `down`

#### Scenario: a failed check does not stop the others {#testing/FR-1101/S2}
- **GIVEN** the module of S1 where the second check fails
- **WHEN** the module runs
- **THEN** the failure carries that check's name, and the other three passed

#### Scenario: a raised check still brings the container down {#testing/FR-1101/S3}
- **GIVEN** the module of S1 where a check raises
- **WHEN** the module ends
- **THEN** the runner saw `down` exactly once

#### Scenario: a converge that fails {#testing/FR-1101/S4}
- **GIVEN** a runner whose `converge` exits non-zero
- **WHEN** the module runs
- **THEN** the module fails once with the step and its output, no `exec` ran, and `down` ran once

#### Scenario: the turn and its wait {#testing/FR-1101/S5}
- **GIVEN** a `turn:` function that waits 250 ms before it admits the module, and a second function that releases it
- **WHEN** the module runs
- **THEN** the turn is taken once and released after `down`, and `waited_ms` in the context is at least 250

### Requirement: `testing/FR-1102` - each tier's total time and each slow file's median are ratcheted in a `time.ceiling`

Each package that has tests SHALL have a `time.ceiling` beside its
`test.ceiling`. A row `wall:<tier>` SHALL give a tier's total run time in
seconds, and a row `median:<path>` SHALL give the median run time, in
milliseconds, of the test file at `<path>` relative to the package. A tier
is `default` or the name of a tagged tier in `ops/tiers.exs`. A file with
no `median:` row SHALL have the budget of two seconds that
`Gatehouse.Tests.Speed` uses, unless it has a `slow:` reason. `time.ceiling`
SHALL be a keyed ceiling, so a row that rises without a `# change:` tail
fails. `mix gatehouse.time --write` SHALL lower rows to a measured value that
fell by a tenth or more, and SHALL NOT raise any row. A `wall` row for a
default run SHALL agree with the `wall` row of `test.ceiling`
(`testing/FR-014`), which stays the one source for it.

#### Scenario: a row for a slow file {#testing/FR-1102/S1}
- **GIVEN** a file with a median of 4100 ms and no row
- **WHEN** `mix gatehouse.time --seed` runs
- **THEN** it adds `median:test/foo_test.exs 4100` with a `# change:` tail naming the seeding change, and adds no row for a file under two seconds

#### Scenario: a file with no row {#testing/FR-1102/S2}
- **GIVEN** a file with a median of 2600 ms, no row and no `slow:` reason
- **WHEN** the budget of the file is read
- **THEN** it is 2000 ms

#### Scenario: a raised row {#testing/FR-1102/S3}
- **GIVEN** a `median:` row of 4100
- **WHEN** a diff sets it to 5000 with no `# change:` tail
- **THEN** the bookkeeping check fails naming the file and the row

#### Scenario: a lowered row {#testing/FR-1102/S4}
- **GIVEN** a row of 4100 and a measured median of 3000
- **WHEN** `mix gatehouse.time --write` runs
- **THEN** the row reads 3000, and a measured median of 4000 leaves it at 4100

#### Scenario: a tier's total {#testing/FR-1102/S5}
- **GIVEN** a `wall:integration_docker` row of 600 and a recorded run of 650 seconds
- **WHEN** the speed check reads the rows
- **THEN** it compares the run with 600 and reports nothing, because 650 is within the fifth over the row that `testing/FR-014` allows

### Requirement: `testing/FR-1103` - a hand-back whose diff makes a file slower than its row is refused

The gate step `time_budget` SHALL, when the hand-back sets
`GATEHOUSE_HANDBACK=1`, compare the median run time in the gate's own run
of each test file the diff selects with its budget (`testing/FR-1102`)
times 1.2, and SHALL refuse a file over it, after rerunning that file alone
once and finding it still over. The refusal SHALL name the file, the
measured median and the budget, and end with the `fix:` line of
`time_budget.slower` from `priv/refusal_fixes.tsv`. The refusal SHALL be
counted in the friction ledger through `Gatehouse.Refusal.friction/1`.
A file the diff does not select SHALL be reported and not refused. A row
raised with a `# change:` tail SHALL be the budget the step reads.

#### Scenario: a diff slows a file {#testing/FR-1103/S1}
- **GIVEN** a file with a row of 2000 whose median in the gate's run is 3100 and 3000 again when rerun alone
- **WHEN** the step runs at hand-back and the diff selects the file
- **THEN** the hand-back is refused, the message names the file, 3100 and 2000, and ends with the `fix:` line

#### Scenario: load, not the file {#testing/FR-1103/S2}
- **GIVEN** the file of S1 whose rerun alone takes 1800
- **WHEN** the step runs
- **THEN** it warns that the file was slow under load and refuses nothing

#### Scenario: a file the diff did not touch {#testing/FR-1103/S3}
- **GIVEN** a file over its row that the diff does not select
- **WHEN** the step runs at hand-back
- **THEN** the step lists it as over budget and refuses nothing

#### Scenario: a new file over two seconds {#testing/FR-1103/S4}
- **GIVEN** a new test file with no row and no `slow:` reason, whose median is 2900
- **WHEN** the step runs at hand-back
- **THEN** the hand-back is refused naming the file, 2900 and 2000

#### Scenario: a raised row with its change {#testing/FR-1103/S5}
- **GIVEN** the file of S1 and a diff that sets its row to 3200 with `# change: some-change`
- **WHEN** the step runs
- **THEN** it refuses nothing

#### Scenario: the refusal is counted {#testing/FR-1103/S6}
- **GIVEN** the refusal of S1
- **WHEN** the friction ledger is read
- **THEN** it holds a row with the key `time_budget.slower` and the fix line without its `fix: ` label

#### Scenario: outside a hand-back {#testing/FR-1103/S7}
- **GIVEN** the file of S1 and no `GATEHOUSE_HANDBACK`
- **WHEN** the step runs in a plain `mix precommit`
- **THEN** it reports the file and refuses nothing
