## ADDED Requirements

### Requirement: `coding-loop/FR-1505` - A slot outlives no loop

A slot of the host's pool SHALL go back to the pool when its loop is stopped, and a take SHALL
return and take a slot whose owner loop has ended or whose loop's recorded OS pid no longer runs
on this host. The holders a waiting run prints SHALL be live loops only.

#### Scenario: A stopped loop's slot is free {#coding-loop/FR-1505/S1}

- **WHEN** `stop --loop ID` ends a loop that holds the only slot of a pool
- **THEN** the slot's owner file is gone and the next run takes the slot without waiting

#### Scenario: An ended holder does not block a take {#coding-loop/FR-1505/S2}

- **WHEN** the owner file of the only slot names a loop whose outcome is set
- **THEN** a new run returns that slot and takes it, and records the returned holder

#### Scenario: A holder whose process is gone does not block a take {#coding-loop/FR-1505/S3}

- **WHEN** the owner file of the only slot names a running loop whose recorded OS pid is not alive
- **THEN** a new run returns that slot and takes it, and the waiting line never names that loop

### Requirement: `coding-loop/FR-1506` - An empty repair is not a repair

A repair round whose commit changes no file SHALL be recorded as `repair_empty` and SHALL NOT
count toward the park limit; a second empty repair in a row SHALL park the run with that reason.

#### Scenario: An empty repair commit leaves the round count {#coding-loop/FR-1506/S1}

- **WHEN** a coder's repair of a red finish gate commits no file change
- **THEN** the run records `repair_empty`, the repair count is unchanged, and a second empty
  repair parks the run naming `repair_empty`

### Requirement: `coding-loop/FR-1507` - Process failures go to the orchestrator

A finish-gate park and a landing that merged with `pushed=false` SHALL each open an inbox item
for the orchestrator, not for the person.

#### Scenario: A parked finish gate is the orchestrator's {#coding-loop/FR-1507/S1}

- **WHEN** a run parks after its repair limit on a red finish gate
- **THEN** the inbox item it opens is addressed to the orchestrator

#### Scenario: An unpushed landing names what to push {#coding-loop/FR-1507/S2}

- **WHEN** a loop lands a change on the host's local main and the push does not happen
- **THEN** an orchestrator item names the merge commit and the remote it has to reach

### Requirement: `coding-loop/FR-1508` - The loop host can generate Phoenix apps

The `loop_host` role SHALL default `lagrange_toolchain_phx_new_accounts` to the loop owner's
account, so tests that generate a Phoenix app run on the loop host.

#### Scenario: The loop owner gets the phx_new archive {#coding-loop/FR-1508/S1}

- **WHEN** the role renders for a host with `lagrange_loop_owner: {name: loop}` and no
  `lagrange_toolchain_phx_new_accounts`
- **THEN** the toolchain's phx_new accounts are `[loop]`
