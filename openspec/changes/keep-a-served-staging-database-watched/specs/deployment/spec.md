## ADDED Requirements

### Requirement: `deployment/FR-387` - a serve probe asks the database

A serving row's probe, at install (`deployment/FR-346`), at converge and in the watch, SHALL ask the row's `serve.health_path` (default `/healthz`) on the row's port and SHALL treat any answer other than 200 as red. A served product's health path SHALL answer non-200 when its database is unreachable or any migration of the release is not applied. When the row sets `serve.pending`, the probe SHALL also evaluate that expression in the release as the row's account and SHALL treat a count above 0 or a failed evaluation as red. `LagrangeHost.LoopRows.check/1` SHALL refuse a `health_path` that is not a path starting with `/`, and a `pending` that is not a non-empty string.

#### Scenario: a release over an empty database is red {#deployment/FR-387/S1}
- **GIVEN** a serving row whose release answers `/` with 200 and `/healthz` with 500 because its database has no tables
- **WHEN** `lagrange-serve ROW --check` runs
- **THEN** it prints `red 500` and exits 1

#### Scenario: an install over it swaps back {#deployment/FR-387/S2}
- **GIVEN** the same release installed as a new release over a row whose previous release is healthy
- **WHEN** the probe window ends
- **THEN** `current` names the previous release again and the command exits 1

#### Scenario: a weak health path is backed by the pending count {#deployment/FR-387/S4}
- **GIVEN** a serving row whose `/healthz` answers 200 on an empty database and whose `serve.pending` expression returns 3
- **WHEN** `lagrange-serve ROW --check` runs
- **THEN** it prints `red pending 3` and exits 1

#### Scenario: a bad health path is refused {#deployment/FR-387/S3}
- **GIVEN** a row whose `serve:` sets `health_path: "healthz"`
- **WHEN** `LoopRows.check/1` reads the rows
- **THEN** it fails naming the row and the path

### Requirement: `deployment/FR-388` - a converge repairs a served database without a reinstall

When a loop host converges a serving row that has a release and whose probe is red, the `loop_host` role SHALL run the current release's migrate as the owner role, restart the unit, probe again and fail the converge naming the row when the probe is still red; each migrate SHALL be a verdict row (`deployment/FR-359`) of gate `serve-migrate`, and a row whose probe is green SHALL be left unchanged.

#### Scenario: a recreated cluster is migrated {#deployment/FR-388/S1}
- **GIVEN** a served row whose database was recreated empty and whose unit still runs its release
- **WHEN** the host converges
- **THEN** the row's migrate runs, `/healthz` answers 200, and the stream holds a green `serve-migrate` row

#### Scenario: a healthy row is untouched {#deployment/FR-388/S2}
- **GIVEN** a served row whose probe is green
- **WHEN** the host converges twice
- **THEN** no migrate runs and every task reports no change

#### Scenario: a migrate that does not help fails the converge {#deployment/FR-388/S3}
- **GIVEN** a served row whose migrate succeeds but whose `/healthz` still answers 500
- **WHEN** the host converges
- **THEN** the play fails naming the row and the stream holds a red `serve-migrate` row

### Requirement: `deployment/FR-389` - a served staging with a broken database is a red verdict within minutes

A loop host SHALL probe every serving row that has a release at least every 2 minutes, SHALL append a `serve-health` verdict row (`deployment/FR-359`) on each change between green and red, and SHALL raise a critical alert in the operator chat while a row stays red, naming the row and its repair command.

#### Scenario: a dropped schema becomes a red row {#deployment/FR-389/S1}
- **GIVEN** a green served row
- **WHEN** its database loses its tables
- **THEN** within 5 minutes the stream holds one red `serve-health` row for the row and the alerting role has sent a critical alert naming `lagrange-serve ROW --migrate`

#### Scenario: an outage is two rows {#deployment/FR-389/S2}
- **GIVEN** the red row of S1 and a repair
- **WHEN** the row stays red for 30 minutes and then answers 200
- **THEN** the stream holds exactly one red and one green `serve-health` row for it

#### Scenario: an install in progress is not an outage {#deployment/FR-389/S3}
- **GIVEN** a `lagrange-serve` install of the row that has restarted its unit
- **WHEN** the watch runs before the release answers
- **THEN** it writes no row
