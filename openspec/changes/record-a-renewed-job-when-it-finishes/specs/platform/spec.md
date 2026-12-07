## MODIFIED Requirements

### Requirement: `platform/FR-338` - a lost node's job runs again in minutes, and a running job is left alone

The platform's job queue SHALL set a job back to available once ten minutes
have passed since its node last renewed it. A node SHALL renew the executing
jobs its own queues run each minute, and SHALL renew none after it has
renewed that job for two hours. A job its node still renews SHALL NOT be
rescued and SHALL NOT be discarded. A renewal SHALL NOT keep a job that
finishes from being recorded finished.

#### Scenario: a job the node runs is not rescued {#platform/FR-338/S1}
- **WHEN** a queue has run a job for fifteen minutes and the keeper has renewed it
- **THEN** the rescuer leaves it executing and its attempt is not spent

#### Scenario: a hung job is bounded {#platform/FR-338/S2}
- **WHEN** a job has been renewed for two hours
- **THEN** the keeper renews it no more and the rescuer takes it

#### Scenario: a lost node's job runs again {#platform/FR-338/S3}
- **WHEN** a job has been executing for eleven minutes with no renewal
- **THEN** the rescuer makes it available

#### Scenario: a renewed job that finishes is recorded finished {#platform/FR-338/S4}
- **GIVEN** a job the keeper renewed while it ran
- **WHEN** the job returns `:ok`
- **THEN** its row is `completed`
