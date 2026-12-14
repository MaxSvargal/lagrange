## ADDED Requirements

### Requirement: `verification/FR-9167` - a task marked `{later: REASON}` is deferred and holds nothing

A task whose line carries `{later: REASON}` SHALL be deferred. A change SHALL count as finished for the dependency rule (`verification/FR-1293`), the readiness check and `held/4` (`verification/FR-9123`) when it has at least one task and every task is ticked or deferred. A cited requirement id SHALL have landed when at least one task names it and every task naming it that is not deferred is ticked, and a deferred task's paths and modules SHALL hold no task of a dependent. `mix gatehouse.openspec.archive_ready` SHALL NOT count a deferred task as not ticked, and the archived change SHALL keep it listed with its marker. The roadmap SHALL count a row's ticked and total tasks without its deferred tasks and give their count as `deferred`; the chain figures of `metrics` SHALL give the deferred tasks of the open changes as their own figure; `mix gatehouse.openspec.status --waiting` SHALL count a change's open tasks without its deferred ones and print the deferred count beside them. The status check SHALL report a `{later: }` marker with no reason.

#### Scenario: a later task does not hold a dependent {#verification/FR-9167/S1}
- **GIVEN** approved A with task 1.1 ticked and task 1.2 `{later: v3}` open, and approved B depending on A that cites nothing of A
- **WHEN** the roadmap is built and the readiness check reads B
- **THEN** B is in wave 0 and startable, and the check reports no dependency finding for B

#### Scenario: totals leave a later task out {#verification/FR-9167/S2}
- **GIVEN** the tree of S1
- **WHEN** the roadmap and the chain figures are built
- **THEN** A's row counts 1 ticked of 1 task and 1 deferred, the figures list A as having every task ticked, and they count 1 deferred task

#### Scenario: a change with a later task can be archived {#verification/FR-9167/S3}
- **GIVEN** change A of S1, valid, its ticked task carrying its notes
- **WHEN** `archive_ready` reads A
- **THEN** no reason names a task that is not ticked

#### Scenario: a later marker states its reason {#verification/FR-9167/S4}
- **GIVEN** a task line carrying `{later: }`
- **WHEN** the status check runs
- **THEN** it reports the task's line and the empty `later` marker

### Requirement: `verification/FR-9168` - a change marked `deferred: WHEN` is never startable and leaves the totals

A change whose `.openspec.yaml` sets `deferred:` to a non-empty value WHEN SHALL be deferred. Its roadmap state SHALL be `deferred` whatever its status, and the roadmap SHALL list each deferred change with WHEN and the open changes that depend on it; such a dependent whose dependency on it is not met (`verification/FR-1293`) SHALL wait with the reason "is deferred until WHEN". The chain figures (`verification/FR-1295`) SHALL leave deferred changes out of the open changes and their shares and list them as deferred.

#### Scenario: a deferred change and its dependent {#verification/FR-9168/S1}
- **GIVEN** approved A with `deferred: v3` and an open task, and approved B depending on A
- **WHEN** the roadmap is built
- **THEN** A's state is `deferred`, the roadmap lists A with v3 and B as its dependent, and B waits on A with the reason "is deferred until v3"

#### Scenario: a deferred change leaves the open count {#verification/FR-9168/S2}
- **GIVEN** the tree of S1
- **WHEN** the chain figures are built
- **THEN** they count 1 open change, B, and list A as deferred
