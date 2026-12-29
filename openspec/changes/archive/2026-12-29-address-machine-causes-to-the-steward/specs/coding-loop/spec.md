## ADDED Requirements

### Requirement: `coding-loop/FR-2061` - a cause the runner can check is a machine park addressed to the orchestrator

Before it parks a run on an ask addressed to the person, the runner SHALL check the run's slot and host for `deps_behind_lock`, `slot_owner`, `disk_floor` and `host_load`, in that order. When one fails, the ask SHALL carry that check's name as its `kind` and its evidence line, and SHALL be addressed to the orchestrator. When every check passes, or a check cannot run, the ask SHALL keep its addressee.

#### Scenario: a slot whose deps are behind its lock parks for the orchestrator {#coding-loop/FR-2061/S1}
- **GIVEN** a run whose coder records `missing_machine` and whose slot's `deps` were fetched for another `mix.lock`
- **WHEN** the runner parks the run
- **THEN** the ask's kind is `deps_behind_lock`, its addressee is the orchestrator, and its evidence names both lock hashes

#### Scenario: a slot of another account parks for the orchestrator {#coding-loop/FR-2061/S2}
- **GIVEN** a run whose coder records `needs_person` and whose slot's `_build` is owned by another account
- **WHEN** the runner parks the run
- **THEN** the ask's kind is `slot_owner` and its addressee is the orchestrator

#### Scenario: a person cause with a healthy machine stays the person's {#coding-loop/FR-2061/S3}
- **GIVEN** a run whose coder records `needs_person` and whose four checks pass
- **WHEN** the runner parks the run
- **THEN** the ask is addressed to the person with no machine kind

### Requirement: `coding-loop/FR-2062` - the steward retries a machine park once its check is green now

A steward `retry` entry that lists `deps_behind_lock`, `slot_owner`, `disk_floor` or `host_load` SHALL run that kind's check on the host the run's loop runs on now before it retries. While the check fails, the pass SHALL record one `waiting` row naming the kind and SHALL NOT retry or count a retry. When it passes, the steward SHALL retry as `coding-loop/FR-793` says, within the bounds of `coding-loop/FR-794`, and the runner SHALL rebuild the slot before the task starts when the kind is `deps_behind_lock` or `slot_owner`.

#### Scenario: a full disk waits, then retries once space is back {#coding-loop/FR-2062/S1}
- **GIVEN** a run parked with kind `disk_floor`, a `retry` entry listing it, and a disk under its floor
- **WHEN** a steward pass runs, the disk is freed, and a second pass runs
- **THEN** the first pass records `waiting: disk_floor` and no retry, and the second records one retry

#### Scenario: a load park retries on the host the loop moved to {#coding-loop/FR-2062/S2}
- **GIVEN** a run parked with kind `host_load` on host `a`, whose loop now runs on host `b` under its load bound
- **WHEN** a steward pass runs
- **THEN** the check reads host `b` and the run is retried
