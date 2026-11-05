## ADDED Requirements

### Requirement: `platform/FR-152` - an effect's attempts live on its job

An effect's attempt count, errors and outcome SHALL be recorded on the
job that runs it and nowhere else. The outbox SHALL keep one receipt per
effect name and key, marked done when an attempt succeeds. A job whose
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

### Requirement: `platform/FR-153` - an operator retries an effect through its job

The operator's effect page SHALL list effect jobs with their receipts,
attempts and last error. Its retry and discard SHALL act on the job. No
other retry path for an effect SHALL exist.

#### Scenario: retry a discarded effect {#platform/FR-153/S1}
- **GIVEN** the discarded job of `platform/FR-152/S1` and a target that now succeeds
- **WHEN** an operator presses retry on the effect page and the queue drains
- **THEN** the job is completed, the receipt is done, and the page shows the effect done

#### Scenario: discard a retrying effect {#platform/FR-153/S2}
- **GIVEN** an effect job in the retrying state
- **WHEN** an operator presses discard on the effect page
- **THEN** the job is cancelled, the receipt stays not done, and the queue runs no further attempt
