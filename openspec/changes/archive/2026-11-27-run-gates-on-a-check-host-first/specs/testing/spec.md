## ADDED Requirements

### Requirement: `testing/FR-1455` - a remote run waits out a busy seat within a bound

`Gatehouse.HeavyRun.Remote.submit/4` SHALL ask the given seats in order to run the gate on the tree, ending at the first seat that starts it. A seat that answers exit 75 before it starts the run SHALL be asked again every `ci: [retry_s:]` seconds (30) until `ci: [busy_s:]` seconds (600) have passed since the first ask, with one line per wait naming the seat, its reason and the seconds waited. A seat that does not answer or refuses otherwise SHALL be passed over. When no seat started the run, the result SHALL name each seat with its last reason.

#### Scenario: a busy seat is asked again until it starts the run {#testing/FR-1455/S1}
- **GIVEN** one seat whose entry exits 75 twice, then starts the run and exits 0
- **WHEN** a precommit is submitted with a retry of 0 s and a bound of 60 s
- **THEN** the seat is asked three times, two wait lines name it as busy, and the result is a run with status 0 on that seat

#### Scenario: a seat busy past the bound gives no run {#testing/FR-1455/S2}
- **GIVEN** one seat whose entry always exits 75
- **WHEN** a precommit is submitted with a bound of 0 s
- **THEN** the result is unavailable and names the seat with its busy reason

#### Scenario: an unreachable seat is passed over {#testing/FR-1455/S3}
- **GIVEN** a first seat whose `ssh` exits 255 before any seat line, and a second seat that starts the run
- **WHEN** a precommit is submitted
- **THEN** the second seat runs it, with no wait line

### Requirement: `testing/FR-1456` - the commit gate runs on a check host first

With `ci: [first: true]` in `.gatehouse.exs`, `Gatehouse.CommitGate` SHALL, when no verdict stands on the staged tree, the run is not in its shadow worktree and the `ci:` seats are not empty, submit the tree as a commit on HEAD to those seats (`testing/FR-1455`) before running any step. A run the host ends with 0 SHALL record the tree's precommit pass naming the seat, and the commit SHALL go on without a local step. A run the host ends with another status but 255 SHALL record a red precommit verdict naming the seat and refuse the commit. When no seat started the run, or the connection was lost after the start (255), the gate SHALL print one line naming the reasons and run the steps locally as without the setting. Under `GATEHOUSE_LOCAL_ONLY=1` the `ci:` seats SHALL be empty.

#### Scenario: a green host run passes the commit without a local step {#testing/FR-1456/S1}
- **GIVEN** `ci: [first: true]`, a `ci:` seat that starts the run on the staged tree and exits 0, and a precommit step that would fail if it ran locally
- **WHEN** the commit gate judges the staged tree
- **THEN** it passes, the step does not run, and the tree's precommit verdict is green with the seat's name

#### Scenario: a red host run refuses the commit {#testing/FR-1456/S2}
- **GIVEN** `ci: [first: true]` and a `ci:` seat that starts the run and exits 1
- **WHEN** the commit gate judges the staged tree
- **THEN** it raises, and the tree's precommit verdict is red naming the seat

#### Scenario: an unreachable host leaves the gate local {#testing/FR-1456/S3}
- **GIVEN** `ci: [first: true]` and a `ci:` seat whose `ssh` exits 255 before any seat line
- **WHEN** the commit gate judges the staged tree
- **THEN** one line names the seat as not running it, the steps run locally, and their verdict has no seat

### Requirement: `testing/FR-1457` - one command sends a gate to a check host

`lagrange-ci DIR GATE [REF]` SHALL refuse with exit 2, contacting no host, a call with another argument count, a GATE other than `precommit`, `prepush` or `step:NAME`, a REF that starts with `-`, or a DIR that holds no `mix.exs` and `.gatehouse.exs`. Otherwise it SHALL run `mix gatehouse.remote GATE [REF] --wait` in DIR, which SHALL submit the tree to the `ci:` seats (`testing/FR-1455`), stream the host's output, exit with the gate's status, and exit 75 naming each seat's reason when no seat started the run. `mix gatehouse.ci.install` SHALL link `lagrange-ci` into `~/.local/bin` (or the `--bin` directory) to the script of its checkout, and SHALL NOT replace a file there that is not a link.

#### Scenario: a busy then free seat runs the gate and gives its status {#testing/FR-1457/S1}
- **GIVEN** a checkout whose `ci:` seat exits 75 once, then starts the run and exits 3
- **WHEN** `mix gatehouse.remote precommit --wait` runs there
- **THEN** it exits 3 after one wait line and the host's output

#### Scenario: a bad call contacts no host {#testing/FR-1457/S2}
- **GIVEN** the script with a stub `ssh` that records any call
- **WHEN** it runs with the gate `deploy`, then with a REF `--upload-pack=x`, then with a DIR that is not a checkout
- **THEN** each exits 2 and the stub records nothing

#### Scenario: the install links the script and keeps a foreign file {#testing/FR-1457/S3}
- **GIVEN** an empty bin directory, then one holding a plain file `lagrange-ci`
- **WHEN** `mix gatehouse.ci.install --bin DIR` runs in each
- **THEN** the first holds a link to the checkout's script, and the second keeps its file and the task exits non-zero naming it
