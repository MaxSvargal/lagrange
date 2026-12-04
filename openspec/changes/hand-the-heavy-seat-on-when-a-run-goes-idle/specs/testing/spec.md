## ADDED Requirements

### Requirement: `testing/FR-1512` - an idle heavy run lets one queued run in

The heavy-run queue SHALL admit the next queued run beside a holder that has no waiting lane, runs at most two lanes or only its reruns, and leaves at least half the seat's cores idle; SHALL admit at most one such guest at a time; SHALL keep the guest under the load ceiling of `testing/FR-1420`; and SHALL name the guest and its holder in its status.

#### Scenario: a queued run starts beside an idle holder {#testing/FR-1512/S1}
- **GIVEN** a holder reporting one running lane, no waiting lane and 12 of 16 cores idle, and one queued run
- **WHEN** the queue checks admission
- **THEN** the queued run starts, and the status names it as the holder's guest

#### Scenario: a busy holder keeps the seat {#testing/FR-1512/S2}
- **GIVEN** a holder reporting four running lanes, or any waiting lane
- **WHEN** the queue checks admission
- **THEN** the queued run keeps waiting

#### Scenario: one guest at a time {#testing/FR-1512/S3}
- **GIVEN** an idle holder with a guest already running and a second queued run
- **WHEN** the queue checks admission
- **THEN** the second run keeps waiting
