## ADDED Requirements

### Requirement: `engine/FR-564` — a cancelled run stops all its work and records one cause

Cancelling a live run SHALL end it cancelled with the cause the caller
named, write one terminal event, remove its queued stage work, and cancel
its open gates in the same step. A stage job that wakes after the run ended
SHALL be refused and SHALL add nothing to the run's history.

#### Scenario: Stop ends the run and its work {#engine/FR-564/S1}
- **WHEN** a person cancels a running run that has queued stage work and an open gate
- **THEN** the run is cancelled with `:cancelled_by_user`, it has one terminal event, no queued work remains, and the gate is cancelled

#### Scenario: a late job changes nothing {#engine/FR-564/S2}
- **WHEN** a stage job for a cancelled run runs
- **THEN** it is refused as not executable and the run's events are unchanged

### Requirement: `engine/FR-565` — cancelling is idempotent, and a run that ended otherwise says so

A second cancellation of a cancelled run SHALL succeed with that run and
SHALL NOT tear it down again. Of two cancellations at once, exactly one
SHALL tear the run down and both SHALL succeed. Cancelling a run that ended
another way SHALL fail naming the run and the state it ended in.

#### Scenario: a second Stop is a no-op {#engine/FR-565/S1}
- **WHEN** a cancelled run is cancelled again
- **THEN** the call succeeds, the run keeps its first end time, and it has one terminal event

#### Scenario: two Stops at once {#engine/FR-565/S2}
- **WHEN** two callers cancel the same running run at the same moment
- **THEN** both succeed and the run has one terminal event

#### Scenario: a completed run is not cancelled {#engine/FR-565/S3}
- **WHEN** a completed run is cancelled
- **THEN** the call fails with `{:run_not_cancellable, id, :completed}`

### Requirement: `engine/FR-566` — a tenant, a thread or a parent stops the runs under it

When a tenant leaves `active`, its live runs, including runs admitted but
never started, SHALL be cancelled with `:cancelled_tenant_inactive`.
Deleting a thread SHALL cancel its live runs with
`:cancelled_thread_deleted`, and a sweep SHALL cancel the runs of a thread
whose delete committed without them. A flow run that stops SHALL cancel
the live child runs it started with `parent: :cancel`, with
`:cancelled_with_parent`, and no other child. One run that cannot be
cancelled SHALL NOT stop the others.

#### Scenario: a suspended tenant's runs stop {#engine/FR-566/S1}
- **WHEN** a tenant with a running run and an admitted run is suspended and the reconcile sweep runs
- **THEN** both runs are cancelled with `:cancelled_tenant_inactive`

#### Scenario: a deleted thread's runs stop {#engine/FR-566/S2}
- **WHEN** a thread with a running run is deleted, or is marked deleted without the delete's own cancellation
- **THEN** the run is cancelled with `:cancelled_thread_deleted`, in the second case by the abandoned-run sweep

#### Scenario: a stopped parent stops only its bound children {#engine/FR-566/S3}
- **WHEN** a flow run with one child started with `parent: :cancel` and one started otherwise is cancelled
- **THEN** the first child is cancelled with `:cancelled_with_parent` and the second keeps running

### Requirement: `engine/FR-567` — a person's sentence reaches the run exactly once

A sentence a person addresses to a running run SHALL be delivered to
exactly one of the run's next boundaries, oldest first, and marked
delivered in the same transaction as the dispatch, so a failed dispatch
leaves it pending. Taking sentences outside a transaction SHALL be refused.
A run that ends with sentences pending SHALL mark them undelivered and
keep them readable, so the person can be told nobody received them.

#### Scenario: concurrent boundaries share no sentence {#engine/FR-567/S1}
- **WHEN** several boundaries of one run take its pending sentences at the same moment
- **THEN** every sentence is taken by exactly one boundary

#### Scenario: an ended run accounts for its sentence {#engine/FR-567/S2}
- **WHEN** a run ends with a sentence pending
- **THEN** the sentence is marked undelivered, is no longer pending, and can still be read

#### Scenario: no transaction, no delivery {#engine/FR-567/S3}
- **WHEN** a caller takes a run's pending sentences with no transaction open
- **THEN** the call fails with `:not_in_transaction` and the sentences stay pending
