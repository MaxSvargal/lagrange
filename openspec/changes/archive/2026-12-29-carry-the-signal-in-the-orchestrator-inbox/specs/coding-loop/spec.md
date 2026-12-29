## ADDED Requirements

### Requirement: `coding-loop/FR-10300` - a repeated alert is one item that counts its repeats

The key of every alert the steward, the health pass or the watch opens SHALL name its class and its subject only, never a count, a duration, a time or a hash of its text. Opening a key that is open SHALL count the repeat on the open item, its `seen` raised by one and `last_seen_at` set to the time, and SHALL open no item. The health pass SHALL count its repeats in one update per pass, and SHALL close an alert whose check passes again (`coding-loop/FR-1617`).

#### Scenario: two passes with different timings keep one item {#coding-loop/FR-10300/S1}
- **GIVEN** a steward whose last five results failed
- **WHEN** the health pass runs at 03:10 and at 04:10, and again after a success
- **THEN** one `alert:steward:failing` item is open after the second pass, `seen` 2 with its `last_seen_at`, and none after the third

#### Scenario: a key raised again counts on the open item {#coding-loop/FR-10300/S2}
- **GIVEN** an open `land_ratio:repo` item
- **WHEN** the same key is opened again with another reason
- **THEN** the open item is returned with `seen` 2 and no second item opens

### Requirement: `coding-loop/FR-10301` - a flow-stopping item is critical

An item SHALL have a `severity`, computed in the store from its key: `critical` for the classes that stop the flow, `pin:` (the loop settings or the runtime unreadable or stale), `land_ratio:` (landing under its floor), `stall:` (an idle loop with work, and the flow floors of the steward: output, seat and finish-park), `alert:stuck:` (a unit with no progress line), `alert:idle:` (every seat idle while work waits) and `alert:delivery:lag:` (a deployed commit behind green); `normal` otherwise. `inbox --critical` SHALL list the critical items only; `inbox --wait N --critical` SHALL return on the first poll that finds a new critical item and SHALL NOT return on a normal one; `brief` SHALL print the open critical items first, in a part the byte cap never drops.

#### Scenario: the flow-stopping classes are critical {#coding-loop/FR-10301/S1}
- **GIVEN** open items keyed `pin:main`, `land_ratio:resher`, `stall:resher`, `alert:stuck:u:x`, `alert:idle:178`, `alert:disk:/srv` and a notice with no key
- **WHEN** the inbox entries are read
- **THEN** the first five are critical and the last two normal

#### Scenario: a critical wait returns on the critical item only {#coding-loop/FR-10301/S2}
- **GIVEN** an orchestrator waiting with `--critical`
- **WHEN** a normal alert opens and then `pin:main`
- **THEN** the wait returns `pin:main` alone

#### Scenario: the brief leads with the critical items {#coding-loop/FR-10301/S3}
- **GIVEN** an open notice and an open `land_ratio:resher` item
- **WHEN** the brief is built
- **THEN** its first part is `critical:` naming `land_ratio:resher`, before `loops:`

### Requirement: `coding-loop/FR-10302` - the person may delegate their items to the orchestrator

A repository of the estate MAY set `person_delegate: [to: :orchestrator, grant: N]`, N citing the person's standing grant. While it is set, the orchestrator's inbox (`inbox --for orchestrator`, its `--wait`) SHALL list the items addressed to the person too, and `answer` and `decide --by orchestrator` SHALL be accepted on them, each decision recorded with `decided_by` `orchestrator (delegated, grant N)`. Without the setting, an item addressed to the person SHALL stay refused to the orchestrator (`coding-loop/FR-054`).

#### Scenario: under the grant the orchestrator decides the person's item {#coding-loop/FR-10302/S1}
- **GIVEN** an estate whose repository sets `person_delegate: [to: :orchestrator, grant: 13]` and an item addressed to the person
- **WHEN** the orchestrator decides it
- **THEN** the orchestrator's inbox lists the person's items and the decision is recorded by `orchestrator (delegated, grant 13)`

#### Scenario: without the setting nothing changes {#coding-loop/FR-10302/S2}
- **GIVEN** an estate whose repository sets no `person_delegate`
- **WHEN** the orchestrator decides an item addressed to the person
- **THEN** it is refused as addressed to the person and the item stays undecided

### Requirement: `coding-loop/FR-10303` - a state item expires after 48 hours

Each health pass SHALL close, in one update, every open `wait`, `notice` and `run_ended` item opened more than 48 hours before, with `closed_as` `expired`. The first pass after this lands SHALL clean the backlog through the same rule. A wait that still holds SHALL be opened again by the next watch tick.

#### Scenario: an old wait, notice and run_ended item expire {#coding-loop/FR-10303/S1}
- **GIVEN** a `wait`, a `notice` and a `run_ended` item opened 49 hours ago, a `wait` opened now and an alert opened 49 hours ago
- **WHEN** the expiry runs
- **THEN** the three old items close as `expired`, the new wait and the alert stay open, and a second run expires nothing

### Requirement: `coding-loop/FR-10304` - the MCP server answers from the loop's host

When the product's hosts file (`coding-loop/FR-404`) names a host whose SSH target is not this machine, the `lagrange-loop` MCP server SHALL run each tool's command on that host, the default entry else the first, as `cd DIR && mix lagrange.loop COMMAND ARGS` over SSH. When the host cannot be reached, the tool SHALL fail saying so and that this machine's store is local and stale, and SHALL NOT answer from it.

#### Scenario: a tool runs on the host entry {#coding-loop/FR-10304/S1}
- **GIVEN** a host entry `gate=gate@far.example:/srv/loop`
- **WHEN** the tool `inbox` is called with `--for orchestrator --critical`
- **THEN** the command runs over SSH on `gate@far.example` in `/srv/loop` and its output is the tool's answer

#### Scenario: an unreachable host is said, not hidden {#coding-loop/FR-10304/S2}
- **GIVEN** the same host entry and SSH exiting 255
- **WHEN** a tool is called
- **THEN** the answer is an error naming the host as not reachable and the local store as stale
