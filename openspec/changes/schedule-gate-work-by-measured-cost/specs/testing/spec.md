## ADDED Requirements

### Requirement: `testing/FR-1217` - steps ready together start by failure rate over duration

A gate SHALL record, for each step of each run, its status and seconds in a step history beside the verdict record. Among steps that are ready together and wait for a slot, the gate SHALL start the step with the highest ratio of failure rate to duration first: the rate is the share of the gate's last 50 recorded runs in which the step failed, the duration the median seconds of its passing runs. A step with fewer than 20 recorded runs SHALL keep its list order, a step that never failed SHALL start after those that did, and an edge a step declares with `needs` or `after` SHALL win over the ratio. The summary, its step order, the exit code and the pass record SHALL be those of a run in list order.

#### Scenario: the likelier and cheaper failure starts first {#testing/FR-1217/S1}
- **GIVEN** two ready steps held to one slot, a fast one that failed in 10 of 50 runs and a slow one that failed in 10 of 50, both with 50 recorded runs
- **WHEN** the gate runs
- **THEN** the fast step starts first, and the summary lists them in list order

#### Scenario: a short history keeps the list order {#testing/FR-1217/S2}
- **GIVEN** the steps of S1 with 5 recorded runs each
- **WHEN** the gate runs
- **THEN** the steps start in list order

#### Scenario: a declared edge wins {#testing/FR-1217/S3}
- **GIVEN** the steps of S1 where the step with the higher ratio needs the other
- **WHEN** the gate runs
- **THEN** the step it needs ends before it starts

### Requirement: `testing/FR-1218` - the run's test files are packed once across the host's workers

A run of the test lanes SHALL pack all its selected files together, longest recorded time first, each into the worker with the least predicted time, over as many workers as the host's test slots after the budget allows. A file with no recorded time SHALL count as the median. A file whose recorded time exceeds the total over the workers SHALL be split by test name from the recorded per-test times, unless its module shares state across tests. The run SHALL print the predicted time of each worker, and the report SHALL name the worker with the longest actual time and the gap to its prediction.

#### Scenario: the files fill the workers evenly {#testing/FR-1218/S1}
- **GIVEN** files of 9, 8, 7, 6, 5 and 5 seconds recorded in two lanes of different directories, and 2 workers
- **WHEN** the run packs them
- **THEN** each worker is predicted at 20 seconds, and no file of one directory is held to a worker of its own

#### Scenario: a file longer than the share is split {#testing/FR-1218/S2}
- **GIVEN** one file of 60 seconds with recorded per-test times, three files of 10 seconds, and 4 workers
- **WHEN** the run packs them
- **THEN** the long file is split by test name and no worker is predicted above 23 seconds

#### Scenario: a file that shares state is not split {#testing/FR-1218/S3}
- **GIVEN** the long file of S2 with a `setup_all` that its tests share
- **WHEN** the run packs them
- **THEN** the file stays whole in one worker

### Requirement: `testing/FR-1219` - gates, heavy runs, lanes and loop sessions are admitted by a memory and core budget

A job that runs on a machine as a gate command, a heavy run, a test lane or a loop session SHALL be admitted only when the sum of the memory and cores of the jobs admitted plus its own is at most the machine's capacity less its reserve, in one ledger per machine shared by all four. A job's memory SHALL be its kind's recorded peak, else the fallback, and its cores its kind's weight. Admitted jobs SHALL be held by a lease the kernel frees when the holder dies, as `testing/FR-935` and `testing/FR-1181` do. Waiters SHALL be admitted in arrival order, except that a job that fits MAY pass a waiter that does not fit once that waiter has waited 60 seconds without being passed twice. A measured peak above the recorded cost SHALL raise the kind's cost for the next admission. A waiter SHALL print for whom it waits and how much it needs.

#### Scenario: two heavy jobs that do not fit take turns {#testing/FR-1219/S1}
- **GIVEN** a ledger of 16 GiB less a 2 GiB reserve, and two jobs of 9 GiB
- **WHEN** both ask to run
- **THEN** the second waits until the first releases, and its wait line names the first

#### Scenario: small jobs share what a large one leaves {#testing/FR-1219/S2}
- **GIVEN** the ledger of S1 with one job of 9 GiB admitted and three jobs of 1 GiB asking
- **WHEN** they ask
- **THEN** all three are admitted together

#### Scenario: a dead holder frees its budget {#testing/FR-1219/S3}
- **GIVEN** an admitted job whose process is killed
- **WHEN** the next job asks
- **THEN** it is admitted at once with no cleanup run

#### Scenario: a peak above the cost raises it {#testing/FR-1219/S4}
- **GIVEN** a kind recorded at 2 GiB whose job peaks at 5 GiB
- **WHEN** the next job of that kind asks
- **THEN** it asks for 5 GiB

### Requirement: `testing/FR-1220` - the landing queue proves several heads in one prepush and bisects on red

The landing queue SHALL take up to `k` ready lane heads in queue order, merge them in a throwaway worktree on the base, run one prepush there and, when it is green, move the base to the merge in one compare-and-swap and record each head as landed. When it is red the queue SHALL bisect: it SHALL prove the first half, then the second, down to one head, land the heads that prove green, and return the culprit to its lane with its findings. A head that does not merge cleanly with the others SHALL leave the batch and land alone. `k` SHALL be the integer in 1 to 8 that maximises heads landed per prepush run under the red rate of the last 50 `handback` verdicts: 8 with no red, 1 above a red rate of 0.3.

#### Scenario: a green batch lands on one prepush {#testing/FR-1220/S1}
- **GIVEN** four clean ready heads and a red rate of 0
- **WHEN** the queue runs
- **THEN** one prepush runs, all four heads land, and the base moved once

#### Scenario: a red batch names the culprit {#testing/FR-1220/S2}
- **GIVEN** four ready heads where the third fails the prepush
- **WHEN** the queue runs
- **THEN** the other three land, the third returns to its lane with its findings, and no more than 4 prepush runs happened

#### Scenario: a conflicting head lands alone {#testing/FR-1220/S3}
- **GIVEN** three ready heads where the second conflicts with the first
- **WHEN** the queue runs
- **THEN** the first and third land in one prepush and the second lands after, rebased

#### Scenario: a high red rate lands one at a time {#testing/FR-1220/S4}
- **GIVEN** a red rate of 0.4 and three ready heads
- **WHEN** the queue picks a batch size
- **THEN** it is 1

### Requirement: `testing/FR-1221` - precommit runs only the tests the diff can reach, and the full suite runs in the queue and on the host

A commit gate SHALL run only the test files the diff can affect: those the compiler's dependency graph selects, the compile-time and runtime dependencies of the changed modules, joined with those `Gatehouse.Tests.Closure` selects for files, globs and routes the compiler cannot see. A test whose closure is the whole tree SHALL NOT run in a commit gate. The gate SHALL print how many test files it ran of the total. The complete suite SHALL run in the landing queue's prepush and in the host's full run, not in the commit gate.

#### Scenario: an unrelated test does not run {#testing/FR-1221/S1}
- **GIVEN** a diff to one module and a test that depends on none of the modules it reaches
- **WHEN** the commit gate selects tests
- **THEN** that test is not run and the count line says so

#### Scenario: a runtime dependency is selected {#testing/FR-1221/S2}
- **GIVEN** a test that calls the changed module only at run time through another module
- **WHEN** the commit gate selects tests
- **THEN** the test is selected

#### Scenario: a file the compiler cannot see is selected {#testing/FR-1221/S3}
- **GIVEN** a test that reads a changed fixture file by a string literal
- **WHEN** the commit gate selects tests
- **THEN** the test is selected

#### Scenario: a whole-tree test waits for the queue {#testing/FR-1221/S4}
- **GIVEN** a test tagged `closure: :tree`
- **WHEN** the commit gate selects tests
- **THEN** it is not selected, and the push gate selects it

### Requirement: `testing/FR-1222` - a step that checks platform behaviour is a platform test that runs once per platform commit

A product gate step whose result depends only on the platform commit the product pins, and which asserts behaviour the platform owns, SHALL NOT run in the product's gates. The platform SHALL run the same assertion in its own gates and SHALL record a row of platform commit, test and status. The product gate SHALL keep a thin check that reads the row for its pinned platform commit and fails when the row is missing or red, and that runs one smoke assertion of the contract. A product's rule over its own code SHALL stay in the product gate.

#### Scenario: a green row for the pin passes {#testing/FR-1222/S1}
- **GIVEN** a product pinned to a platform commit with a green row for every moved test
- **WHEN** the thin check runs
- **THEN** it passes without running a moved test

#### Scenario: a missing or red row fails {#testing/FR-1222/S2}
- **GIVEN** a pin with no row, and a pin with a red row
- **WHEN** the thin check runs
- **THEN** each fails, naming the platform commit and the test

#### Scenario: a row for another commit is not read {#testing/FR-1222/S3}
- **GIVEN** a green row for the previous pin only
- **WHEN** the thin check runs at the new pin
- **THEN** it fails as missing

#### Scenario: a product rule stays {#testing/FR-1222/S4}
- **GIVEN** a step that checks a rule over the product's own code
- **WHEN** the moved set is computed
- **THEN** that step is not in it
