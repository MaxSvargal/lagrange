## ADDED Requirements

### Requirement: `coding-loop/FR-10397` - every arrived task-gate verdict is absorbed

Each time the runner drains the task-gate verdicts that arrived, it SHALL absorb every item of the drain, in order, exactly once: record its `task_verdict`, stash its red for the next turn of its change, rerun its harness end or record its supersession. A gaming verdict SHALL refuse the next turn of its own change, whichever change the runner is on, and SHALL NOT stop the absorption of the items after it.

#### Scenario: a red after a gaming item in one drain is kept {#coding-loop/FR-10397/S1}
- **GIVEN** the task gate of task 1.1 ends gaming and that of task 1.2 ends red, and both arrive before the same turn
- **WHEN** the runner drains them
- **THEN** a `task_verdict` is recorded for 1.1 and for 1.2, and the run is refused for gaming

### Requirement: `coding-loop/FR-10398` - one classifier gives a log its owner

`Lagrange.Loop.Verdict.classify/1` SHALL give a failed gate or train run one owner, `code`, `harness` or `base_red`, and a cause, from its exit status, log, environment, failing steps, findings, failures and memory-pressure reading, by ordered rules where the first match wins. The gate's parse, the run class, the harness verdict and the train class SHALL take the owner from it. A dependency that could not compile, a stop at the wall time or exit 124, an exit 137 or a VM-ceiling halt, and a train red of timeouts over enough shards and files whose memory pressure was not read SHALL be `harness`; a failed run naming no step, finding or failure SHALL be `harness`. No other module of the verdict path SHALL define a `classify` or a `harness?`. A VM-ceiling halt is the harness's because the ceiling is the seat's share (`verification/FR-1179`); `coding-loop/FR-1590` keeping it `real` is retired by SCR-001 of this change.

#### Scenario: stored incident logs have one owner {#coding-loop/FR-10398/S1}
- **GIVEN** the stored logs of the 12-04 hostname red, the 12-05 serial exit 137, the 12-13 dependency compile failure, the 12-19 VM-ceiling halt and a 12-19 wall-time stop
- **WHEN** each is fed to the gate's parse, the run class, the harness verdict, the train class and `Verdict.classify/1`
- **THEN** all five give the hostname red `code` and the others `harness`

#### Scenario: unread memory pressure is the harness's {#coding-loop/FR-10398/S2}
- **GIVEN** a train red of 21 timeouts over 7 files in 4 shards with no pressure reading
- **WHEN** every classifier reads it
- **THEN** each gives `harness`

#### Scenario: one module classifies {#coding-loop/FR-10398/S3}
- **GIVEN** the modules `gate`, `gate_class`, `harness_verdict`, `harness_class` and `verdict`
- **WHEN** their definitions are scanned
- **THEN** only `Lagrange.Loop.Verdict` defines `classify` and `harness?`

#### Scenario: a ceiling halt at the seat's share is harness {#coding-loop/FR-10398/S4}
- **GIVEN** a train halt with status 137 and the ceiling line under pressure 48%
- **WHEN** the queue classes it
- **THEN** the class is `harness` and one rerun is queued

### Requirement: `coding-loop/FR-10399` - a diff verdict holds for its tree and base only

The `readonly` step SHALL fail, never pass, where git cannot read the checkout, naming git's answer. A recorded `precommit` verdict SHALL carry `fork`, the base input (`Gatehouse.Base.inputs/1`) it judged, and SHALL be reused only where the reader's base input is the same; a row without `fork` stands.

#### Scenario: an unreadable checkout fails readonly {#coding-loop/FR-10399/S1}
- **GIVEN** a branch that edits a read-only path, and a `.git` file naming a missing directory
- **WHEN** an agent runs `readonly`
- **THEN** the step fails with "cannot read the git checkout"

#### Scenario: a pass on another fork is no verdict {#coding-loop/FR-10399/S2}
- **GIVEN** a precommit pass recorded on tree `t1` against `main`
- **WHEN** the verdict of `t1` is read against a base whose fork differs
- **THEN** no verdict is returned

### Requirement: `coding-loop/FR-1590` - a red of memory thrash is classed harness and skips the culprit search

A red train run whose failures are all ExUnit timeouts or `DBConnection` checkout errors, over at least 3 shards and 5 test files, while the seat's memory pressure (`full avg60`) over the run's last 10 minutes was at or over the `harness_pressure` bound (30% when unset), SHALL be classed `harness`. The culprit search SHALL NOT run for it. It SHALL be rerun once after the seat is admitted again, recorded with its failure counts and the pressure reading, and its entries SHALL NOT be held. A run with a failure that is neither a timeout nor a checkout error SHALL keep its `real` class.

#### Scenario: thrash timeouts over many shards are harness {#coding-loop/FR-1590/S1}
- **GIVEN** a red run with 56 timeout and checkout failures over 19 files in 8 shards and `full avg60` 48%
- **WHEN** the queue classes it
- **THEN** the class is `harness`, no culprit search starts, the entries are not held and one rerun is queued

#### Scenario: the same failures on a calm seat stay real {#coding-loop/FR-1590/S2}
- **GIVEN** the failures of S1 and `full avg60` 2%
- **WHEN** the queue classes the run
- **THEN** the class is `real`

#### Scenario: one assertion failure keeps the red real {#coding-loop/FR-1590/S3}
- **GIVEN** the setting of S1 plus one assertion failure in another file
- **WHEN** the queue classes the run
- **THEN** the class is `real`

#### Scenario: a second harness red is held for a person {#coding-loop/FR-1590/S5}
- **GIVEN** the rerun of S1 ending harness again
- **WHEN** the queue judges it
- **THEN** it is held with the evidence and no third run is queued

## REMOVED Requirements

### Requirement: `coding-loop/FR-1590` - a memory-thrash red is classed harness and skips the culprit search

**Reason**: its ceiling clause and S4 contradict `coding-loop/FR-10398/S4` (SCR-001).
**Migration**: the requirement stands under the same id in the text added above, without that clause.
