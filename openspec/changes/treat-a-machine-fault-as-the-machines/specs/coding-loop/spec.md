## ADDED Requirements

### Requirement: `coding-loop/FR-10195` - a machine fault is retried, then alerted, never asked

The settle pass SHALL read an ask naming a machine fault (EPERM or "not owner", ENOSPC, a missing command, a seat template failure, a docker daemon or test database the host routes to a seat; `Blocked.env_fault/1`) as the class `environment`, before any other class of its text: it SHALL withdraw the run so the watch starts the task again on a fresh slot while the task has fewer than `Blocked.env_limit/0` such retries, and then open one alert addressed to the orchestrator. It SHALL NOT escalate it to the person. A coder's escalation naming a machine fault SHALL hold on `env:CAUSE` as `coding-loop/FR-10182` holds a harness cause.

#### Scenario: a "not owner" copy is retried, then alerted {#coding-loop/FR-10195/S1}
- **GIVEN** a run asking "cp deps/ash/priv/x: EPERM (not owner); the deps owner must fix it" and one naming ENOSPC
- **WHEN** the settle pass runs, and the first task parks on the same ask after each retry
- **THEN** each is retried, the fourth ask of the task opens one orchestrator alert, and no item is addressed to the person

#### Scenario: a missing docker daemon or test database is the machine's {#coding-loop/FR-10195/S2}
- **GIVEN** the asks of 178 on 2026-12-20 naming a seat account's rootless docker daemon, "docker daemon for user dev3bel" and "a docker or PostgreSQL test host"
- **WHEN** the settle pass reads each, and a coder's `product_question` names one
- **THEN** each is the machine fault `test_db`, settled as `environment`, and the escalation holds on `env:test_db`

### Requirement: `coding-loop/FR-10196` - the runner's deps sync shares what it writes

After the deps sync of `coding-loop/FR-2241` moved a dependency in a slot of a set-group-ID pool directory, the runner SHALL share the slot with the pool group (`deployment/FR-525`), so a turn run as a pool user can write the files the sync wrote.

#### Scenario: a fetched dependency is group-writable {#coding-loop/FR-10196/S1}
- **GIVEN** a slot in a pool directory of mode 2775 whose `deps/dep` is off its lock
- **WHEN** the sync's fetch leaves a file of mode 0644
- **THEN** the file has the pool's group and group read and write

### Requirement: `coding-loop/FR-10197` - an ask that waits on the machine stays the machine's

An ask that waits on the machine, a usage limit refusal (`coding-loop/FR-013`) or a machine fault (`coding-loop/FR-10195`), SHALL be settled by the runner and MAY be answered by the orchestrator even when its item is escalated to the person. Any other item addressed to the person SHALL stay refused to the orchestrator (`coding-loop/FR-054`).

#### Scenario: an escalated machine fault is answered and retried {#coding-loop/FR-10197/S1}
- **GIVEN** a machine-fault ask and a product question, each escalated to the person
- **WHEN** the orchestrator answers both and the settle pass runs
- **THEN** the machine-fault answer is recorded and its next run retried, and the product question's answer is refused as addressed to the person

#### Scenario: an escalated limit ask is retried once a probe is accepted {#coding-loop/FR-10197/S2}
- **GIVEN** a run parked on a limit refusal whose item is escalated to the person
- **WHEN** the settle pass runs and a probe session is accepted
- **THEN** the run is retried

### Requirement: `coding-loop/FR-10198` - an orphan alert closes with its cause

Each watch tick SHALL close every open `harness:CHANGE:TASK:orphaned` alert whose run is no longer among the runs `Reap.orphan_asks/1` alerts on: withdrawn, answered, ended, or its task ticked.

#### Scenario: a withdrawn run's orphan alert closes {#coding-loop/FR-10198/S1}
- **GIVEN** a run resumed `Reap.limit/0` times, whose orphan alert is open
- **WHEN** the run is withdrawn and the watch ticks
- **THEN** the alert is closed
