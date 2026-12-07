## ADDED Requirements

### Requirement: `coding-loop/FR-2119` - a task names its live check and the check must exist

A task line MAY carry `Live-check: <product>/<name>`. `mix openspec.check`
SHALL refuse a marker whose `openspec/live-checks/<name>.exs` in that product
does not exist, whose `sql` is not one `SELECT` or `WITH ... SELECT`
statement, or whose `pass` rule names a column the query does not return.

#### Scenario: a defined check passes the check {#coding-loop/FR-2119/S1}
- **GIVEN** a task with `Live-check: demo/plans` and a definition of one `SELECT` with a rule over its columns
- **WHEN** `mix openspec.check` runs
- **THEN** it passes

#### Scenario: a missing definition is refused {#coding-loop/FR-2119/S2}
- **GIVEN** the task and no definition file
- **WHEN** the check runs
- **THEN** it names the task and the missing file

#### Scenario: a writing query is refused {#coding-loop/FR-2119/S3}
- **GIVEN** a definition whose `sql` is an `UPDATE` or two statements
- **WHEN** the check runs
- **THEN** it refuses naming the statement

### Requirement: `coding-loop/FR-2120` - a scheduled job runs each named check read-only on production

`mix lagrange.loop live_checks` SHALL, for each unticked task naming a check,
run its query on the product's host through the host inventory and
`mix host.query`, which SHALL run it in a read-only transaction on the host.
It SHALL send no credential. It SHALL append the status (`pass`, `fail` or
`unreachable`), the time, the commit and the row to the change's
`live-checks.tsv`, and SHALL try an unreachable host again at the next tick.

#### Scenario: a result is recorded {#coding-loop/FR-2120/S1}
- **GIVEN** a stub host answering one row that meets the rule
- **WHEN** the job runs
- **THEN** `live-checks.tsv` holds one `pass` line with the row and the time

#### Scenario: a write is impossible {#coding-loop/FR-2120/S2}
- **GIVEN** the stub host's database in read-only mode and a query that would insert
- **WHEN** `mix host.query` runs it
- **THEN** it fails, the job records `fail` with the error, and the table is unchanged

#### Scenario: an unreachable host is retried {#coding-loop/FR-2120/S3}
- **GIVEN** a host that refuses the connection
- **WHEN** the job runs twice
- **THEN** it records `unreachable` once per run and opens no pass or fail item

### Requirement: `coding-loop/FR-2121` - a result opens an item and never ticks

A `pass` SHALL open an inbox item keyed `live-check:<change>:<task>` reading
"tick with this evidence" with the row. A `fail` SHALL open a fix item with
the row and the rule. The job SHALL NOT tick a task or edit `tasks.md`.

#### Scenario: a pass asks for the tick {#coding-loop/FR-2121/S1}
- **GIVEN** the recorded pass of `coding-loop/FR-2120/S1`
- **WHEN** the job finishes
- **THEN** one item keyed `live-check:<change>:<task>` carries the row, and the task stays unticked

#### Scenario: a fail opens a fix item {#coding-loop/FR-2121/S2}
- **GIVEN** a row that breaks the rule
- **WHEN** the job runs
- **THEN** a fix item names the row and the rule, and the task stays unticked

#### Scenario: a changed status replaces the item {#coding-loop/FR-2121/S3}
- **GIVEN** an open fix item and a later pass
- **WHEN** the job runs
- **THEN** one item remains, the pass one
