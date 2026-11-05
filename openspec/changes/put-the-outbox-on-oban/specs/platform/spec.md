## ADDED Requirements

### Requirement: `platform/FR-152` - an effect's attempts live on its job

An effect's attempt count, errors and outcome SHALL be recorded on the
job that runs it and nowhere else. The outbox SHALL keep one receipt per
tenant, effect name and key, marked done when an attempt succeeds; a
receipt done for one tenant SHALL NOT suppress the same effect and key
for another tenant. A job whose
receipt is already done SHALL finish without running the effect.

#### Scenario: a failing effect {#platform/FR-152/S1}
- **GIVEN** an effect declared with 3 attempts whose target fails each time with `:timeout`
- **WHEN** the action commits and the queue drains
- **THEN** the effect's job is discarded with 3 attempts and an errors list naming `:timeout`, its receipt is not done, and no other row holds an attempt count

#### Scenario: a second recording after success {#platform/FR-152/S2}
- **GIVEN** an effect whose receipt for key `k1` is done
- **WHEN** an action records the same effect with key `k1` again and the queue drains
- **THEN** the target is not called again

#### Scenario: a duplicate job {#platform/FR-152/S3}
- **GIVEN** two jobs for one effect and key, the first of which succeeds
- **WHEN** the second runs
- **THEN** it completes without calling the target

#### Scenario: one key in two tenants {#platform/FR-152/S4}
- **GIVEN** tenant A's done receipt for effect `notify` and key `k1`
- **WHEN** tenant B records `notify` with key `k1` and the queue drains
- **THEN** the target is called once for tenant B

### Requirement: `platform/FR-153` - an operator retries an effect through its job

An effect's receipt SHALL show its job's state, attempts and last error.
The receipt's retry and discard, which the operator's effect page calls,
SHALL act on the job. No other retry path for an effect SHALL exist.

#### Scenario: retry a discarded effect {#platform/FR-153/S1}
- **GIVEN** the discarded job of `platform/FR-152/S1` and a target that now succeeds
- **WHEN** an operator retries the receipt and the queue drains
- **THEN** the job is completed, and the receipt is done and shows the job's state as completed

#### Scenario: discard a retrying effect {#platform/FR-153/S2}
- **GIVEN** an effect job in the retrying state
- **WHEN** an operator discards the receipt
- **THEN** the job is cancelled, the receipt stays not done, and the queue runs no further attempt

## MODIFIED Requirements

### Requirement: `platform/FR-021` — an action's side effects are declared and run from an outbox

A resource SHALL declare each side effect of its actions: what runs, on
which actions, under which idempotency key, how many times it is retried,
and under which condition it applies. Declaring the effect SHALL be enough
to make it happen. No caller and no change module SHALL enqueue it by hand.

The effect SHALL be recorded in the same transaction as the action. A
rolled-back action SHALL leave no effect behind, and nothing external SHALL
run before the commit. One effect name and key SHALL run at most once to
success, however many times it is recorded, including by concurrent
transactions.

A failing effect SHALL be retried up to its declared count. Each attempt
and its last error SHALL be recorded on the job that runs the effect,
where an operator can read them through the effect's receipt. The
action's result SHALL NOT depend on the effect: once the action has
committed, it has succeeded.

#### Scenario: a rolled-back action leaves no effect {#platform/FR-021/S1}
- **WHEN** an invitation is created inside a transaction that then rolls back
- **THEN** no `send_invitation` effect is recorded for it, and nothing ran before the rollback

#### Scenario: an effect key recorded twice runs once {#platform/FR-021/S2}
- **WHEN** the `send_invitation` effect of one invitation is recorded a second time and the effects run
- **THEN** the second recording reports a duplicate and the effect runs once

#### Scenario: a failing effect retries and records its error {#platform/FR-021/S3}
- **WHEN** an invitation is created and its mail effect fails twice
- **THEN** the invitation was created, and the effect's job shows two attempts, the last error, and a state that is neither completed nor discarded, which its receipt reads
