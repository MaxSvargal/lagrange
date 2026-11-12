## ADDED Requirements

### Requirement: `testing/FR-1217` - a gate verdict is a fact about a tree, and only a real verdict is kept

Every record of a gate's pass SHALL be keyed by the tree hash it judged: the precommit verdict, a gate's pass row in `_build/<gate>.passed`, the step ledger and the verdict record. A full green `prepush`, whether run by Gatehouse or recorded by `mix gatehouse.passed.record prepush`, SHALL also append a `prepush` row with status `ok`, its tree and its commit to the verdict record. `mix gatehouse.passed GATE COMMIT`, and so the pre-push hook, SHALL accept COMMIT when a pass is recorded for the tree of COMMIT in the verdict record or the ledger, and SHALL match by commit only a ledger row that holds no tree. A verdict SHALL be recorded only for a run that ended with every step passed, or with at least one step failed on a finding. A run that timed out, was killed by a signal or the OOM killer, was cancelled, or ended `environment` SHALL record no verdict, SHALL leave the earlier rows as they were, and SHALL leave its tree free to be proved again.

#### Scenario: a reworded commit keeps its pass {#testing/FR-1217/S1}
- **GIVEN** `mix prepush` passed on a clean tree at commit C with tree T, and commit C2 that only rewords C's message, so its tree is T
- **WHEN** C2 is pushed to `main`
- **THEN** the hook starts no step and the push proceeds

#### Scenario: another tree is refused {#testing/FR-1217/S2}
- **GIVEN** the pass of S1 and a commit C3 whose tree is not T
- **WHEN** C3 is pushed to `main`
- **THEN** the hook refuses it naming `mix prepush`

#### Scenario: an alias pass is a tree verdict {#testing/FR-1217/S3}
- **GIVEN** a product whose `prepush` alias ends with `gatehouse.passed.record prepush`, run green on a clean tree T
- **WHEN** the verdict record is read for T
- **THEN** it holds a `prepush` row with status `ok`

#### Scenario: an ungraded run records nothing {#testing/FR-1217/S4}
- **GIVEN** a `prepush` on tree T that is cancelled, a second killed by the OOM killer, and a third that ends `environment`
- **WHEN** each run ends
- **THEN** no row for T is written, and the next proof of T runs

### Requirement: `testing/FR-1218` - one prepush per tree across the hosts that run a product's gates

For a product whose `.gatehouse.exs` names a pass host (`passes: [host: "<ssh-target>:<checkout-path>"]`), the pass host's verdict record SHALL be the record every runner of `prepush` on that host reads and writes: the watch's staging step, `lagrange-prepush` in each seat's clone, and `mix gatehouse.passed.import` and `export`. Before it starts a run, each of them SHALL look up the tree, and a tree with a recorded pass SHALL start no step: `lagrange-prepush` SHALL print the verdict and exit 0 without starting a unit, and the staging step SHALL deploy without a run. When the local verdict record has no pass for the pushed tree, the pre-push hook SHALL import the pass host's row for that tree before it refuses. After it accepts a push on a local pass, the hook SHALL export that row to the pass host. An imported or exported row SHALL name its source host and SHALL be accepted only when its tree is the tree being judged. A failed read or write on the pass host SHALL never block a push that a local pass accepts, and SHALL be named in the hook's output.

#### Scenario: the host's pass serves the push {#testing/FR-1218/S1}
- **GIVEN** the pass host records a `prepush` pass on tree T, and a clean local checkout at a commit with tree T and no local pass
- **WHEN** that commit is pushed to `main`
- **THEN** the hook imports the row, starts no step, the push proceeds, and the local record holds the row with its source host

#### Scenario: a local pass serves staging {#testing/FR-1218/S2}
- **GIVEN** a local `prepush` pass on tree T exported to the pass host by an accepted push
- **WHEN** the watch's staging step considers a head with tree T
- **THEN** it runs no `prepush` and goes on to deploy

#### Scenario: the host does not prove a passed tree twice {#testing/FR-1218/S3}
- **GIVEN** the pass host records a pass on tree T
- **WHEN** `lagrange-prepush main C` starts for a commit C with tree T
- **THEN** no unit is started, it prints the recorded verdict and exits 0

#### Scenario: an unreachable host refuses only an unproven push {#testing/FR-1218/S4}
- **GIVEN** a pass host the ssh read cannot reach, one push with a local pass and one without
- **WHEN** both are pushed
- **THEN** the first proceeds and names the failed export, the second is refused naming `mix prepush` and the failed read, and nothing is recorded for it

### Requirement: `testing/FR-1219` - steps ready together start by failure rate over duration

Among steps that are ready together and wait for a slot, a gate SHALL start the step with the highest ratio of failure rate to duration first, read from the `gate_step` events the gate already writes: the rate is the share of the gate's last 50 graded runs in which the step failed, the duration the median seconds of its passing runs. A run that recorded no verdict under `testing/FR-1217` SHALL not count. A step with fewer than 20 counted runs SHALL keep its list order, a step that never failed SHALL start after those that did, and an edge a step declares with `needs` or `after` SHALL win over the ratio. The summary, its step order, the exit code and the pass record SHALL be those of a run in list order.

#### Scenario: the likelier and cheaper failure starts first {#testing/FR-1219/S1}
- **GIVEN** two ready steps held to one slot, a fast one and a slow one, each failed in 10 of 50 counted runs
- **WHEN** the gate runs
- **THEN** the fast step starts first, and the summary lists them in list order

#### Scenario: a short history keeps the list order {#testing/FR-1219/S2}
- **GIVEN** the steps of S1 with 5 counted runs each
- **WHEN** the gate runs
- **THEN** the steps start in list order

#### Scenario: a declared edge wins {#testing/FR-1219/S3}
- **GIVEN** the steps of S1 where the step with the higher ratio needs the other
- **WHEN** the gate runs
- **THEN** the step it needs ends before it starts

### Requirement: `testing/FR-1220` - the run's test files are packed once across the host's workers

A run of the test lanes SHALL pack all its selected files together, longest recorded time first, each into the worker with the least predicted time, over as many workers as the host's test slots allow. A file with no recorded time SHALL count as the median. A file whose recorded time exceeds the total over the workers SHALL be split by test name from the recorded per-test times, unless its module shares state across tests. The run SHALL print the predicted time of each worker, and the report SHALL name the worker with the longest actual time and the gap to its prediction.

#### Scenario: the files fill the workers evenly {#testing/FR-1220/S1}
- **GIVEN** files of 9, 8, 7, 6, 5 and 5 seconds recorded in two lanes of different directories, and 2 workers
- **WHEN** the run packs them
- **THEN** each worker is predicted at 20 seconds, and no file of one directory is held to a worker of its own

#### Scenario: a file longer than the share is split {#testing/FR-1220/S2}
- **GIVEN** one file of 60 seconds with recorded per-test times, three files of 10 seconds, and 4 workers
- **WHEN** the run packs them
- **THEN** the long file is split by test name and no worker is predicted above 23 seconds

#### Scenario: a file that shares state is not split {#testing/FR-1220/S3}
- **GIVEN** the long file of S2 with a `setup_all` that its tests share
- **WHEN** the run packs them
- **THEN** the file stays whole in one worker

### Requirement: `testing/FR-1221` - the landing queue proves several heads in one prepush and bisects on red

The landing queue SHALL take up to `k` ready lane heads in queue order, merge them in a throwaway worktree on the base, run one prepush there and, when it is green, move the base to the merge in one compare-and-swap and record each head as landed. The batch's verdict SHALL be a verdict on the merge's tree under `testing/FR-1217`, so a later run on that tree starts no step. When it is red the queue SHALL bisect: it SHALL prove the first half, then the second, down to one head, land the heads that prove green, and return the culprit to its lane with its findings. A head that does not merge cleanly with the others SHALL leave the batch and land alone. `k` SHALL be the integer in 1 to 8 that maximises heads landed per prepush run under the red rate of the last 50 graded `handback` verdicts: 8 with no red, 1 above a red rate of 0.3.

#### Scenario: a green batch lands on one prepush {#testing/FR-1221/S1}
- **GIVEN** four clean ready heads and a red rate of 0
- **WHEN** the queue runs
- **THEN** one prepush runs, all four heads land, the base moved once, and the staging step runs no prepush on the new base

#### Scenario: a red batch names the culprit {#testing/FR-1221/S2}
- **GIVEN** four ready heads where the third fails the prepush
- **WHEN** the queue runs
- **THEN** the other three land, the third returns to its lane with its findings, and no more than 4 prepush runs happened

#### Scenario: a conflicting head lands alone {#testing/FR-1221/S3}
- **GIVEN** three ready heads where the second conflicts with the first
- **WHEN** the queue runs
- **THEN** the first and third land in one prepush and the second lands after, rebased

#### Scenario: a high red rate lands one at a time {#testing/FR-1221/S4}
- **GIVEN** a red rate of 0.4 and three ready heads
- **WHEN** the queue picks a batch size
- **THEN** it is 1

### Requirement: `testing/FR-1222` - a step that checks platform behaviour runs once per platform version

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
