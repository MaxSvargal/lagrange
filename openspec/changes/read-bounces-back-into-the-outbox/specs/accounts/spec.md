## ADDED Requirements

### Requirement: `accounts/FR-086` - a permanent bounce marks the message it answers

`lagrange_kernel` SHALL read the delivery status notifications that
arrive in the product's bounce mailbox and match each to the outbox row
whose message id it names. A notification of a permanent failure (a
status of class 5) SHALL mark that row bounced with the status code and
the redacted reply text, and a bounced row SHALL NOT be sent again. A
notification of a temporary delay (a status of class 4) SHALL be
recorded and SHALL NOT change the row. A file that is not a notification,
or names no row, SHALL stay unmodified in the mailbox and be counted.
Reading the same notification twice SHALL change nothing. No address and
no secret SHALL appear in a log line or a stored reply.

#### Scenario: a permanent bounce {#accounts/FR-086/S1}
- **GIVEN** a sent outbox row and a `5.1.1` notification naming its message id
- **WHEN** the reader runs
- **THEN** the row is bounced with `5.1.1` and the redacted reason, and the file is marked handled

#### Scenario: a delay changes nothing {#accounts/FR-086/S2}
- **GIVEN** a `4.4.1` notification for a sent row
- **WHEN** the reader runs
- **THEN** the row stays sent, and the delay is recorded

#### Scenario: a file that names no row {#accounts/FR-086/S3}
- **GIVEN** a notification whose message id matches no row, and an ordinary message
- **WHEN** the reader runs
- **THEN** both files stay unmodified and the unmatched count is two

#### Scenario: reading twice {#accounts/FR-086/S4}
- **GIVEN** the notification of the first scenario, handled
- **WHEN** the reader runs again with a copy of the same file
- **THEN** the row is unchanged and the copy is marked handled
