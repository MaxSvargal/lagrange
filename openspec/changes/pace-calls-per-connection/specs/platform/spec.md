## ADDED Requirements

### Requirement: `platform/FR-303` - a connection's calls keep to its rate, and waiting spends no attempt

A connection SHALL have a rate of calls per minute: the one an owner set,
else its provider's default, else none. Attempts and polls through a
connection with a rate SHALL be spaced so that no more than the rate start
in any minute, across every node and worker. An attempt that must wait
SHALL be held until its turn without counting as an attempt and without
calling the provider. Checking a connection on activation SHALL NOT wait
for the rate.

#### Scenario: a backlog keeps to the rate {#platform/FR-303/S1}
- **GIVEN** an active connection with a rate of 60 per minute and a stub provider that accepts every message
- **WHEN** 150 messages are queued at once and their jobs run on a test clock
- **THEN** the stub received at most 60 calls in any 60 seconds, all 150 messages are accepted, and each has an attempt count of 1

#### Scenario: concurrent workers share one rate {#platform/FR-303/S2}
- **GIVEN** the connection of S1 and four workers taking slots at the same moment
- **WHEN** 20 slots are taken concurrently
- **THEN** the 20 slots are distinct and at least one second apart

#### Scenario: an owner lowers the rate {#platform/FR-303/S3}
- **GIVEN** a provider whose default rate is 60 per minute
- **WHEN** an owner sets the connection's rate to 6 per minute and 3 messages are queued
- **THEN** the second call starts no sooner than 10 seconds after the first

### Requirement: `platform/FR-304` - a provider's "slow down" holds the connection without counting a failure

When a provider answers that the account calls too often, the connection
SHALL hold every message until the time the provider named, or until a
default pause when it named none. The answer SHALL count neither as an
attempt of the message nor as a failure of the connection.

#### Scenario: the provider names a pause {#platform/FR-304/S1}
- **GIVEN** a connection whose stub answers "too many requests" with a pause of 30 seconds once and then accepts
- **WHEN** a message is queued and its jobs run
- **THEN** the second call starts no sooner than 30 seconds after the first, the message is accepted with an attempt count of 1, and the connection's failure count is unchanged

#### Scenario: no pause named {#platform/FR-304/S2}
- **GIVEN** a stub that answers "too many requests" with no pause
- **WHEN** a message is queued and its first job runs
- **THEN** the connection is held for the default pause of 60 seconds, and a second message queued meanwhile is not sent before it ends

### Requirement: `platform/FR-305` - a provider declares its rate and its "slow down" once, for every product

A provider adapter SHALL declare its default rate and SHALL mark a "slow
down" answer through the platform's interface; a product SHALL write no
pacing code. An HTTP 429 answer through the platform's HTTP client SHALL be
such an answer, carrying the pause its `Retry-After` names.

#### Scenario: a fixture provider over HTTP {#platform/FR-305/S1}
- **GIVEN** a fixture product whose provider declares 120 per minute and calls a test server that answers 429 with `Retry-After: 5` once
- **WHEN** the product queues two messages
- **THEN** the second call to the server starts no sooner than 5 seconds after the 429, both messages are accepted, and the product's code holds no pacing call
