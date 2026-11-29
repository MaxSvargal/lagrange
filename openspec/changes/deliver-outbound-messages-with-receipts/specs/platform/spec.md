## ADDED Requirements

### Requirement: `platform/FR-296` - an outbound message is queued once per key, with the change that caused it

A product SHALL queue an outbound message for a direction with an
idempotency key, inside the transaction of the change that causes it. A
second queueing with the same key in the same organization and direction
SHALL return the first message and SHALL NOT cause a second provider call.
A queueing whose transaction rolls back SHALL leave no message and SHALL
cause no provider call. The provider SHALL be called only after the
transaction commits, never inside it.

#### Scenario: a double click sends once {#platform/FR-296/S1}
- **GIVEN** an active default SMS connection whose stub provider accepts every message
- **WHEN** the same message is queued twice with key `order-17:sms` in two transactions
- **THEN** both calls return the same message, and the stub received one call

#### Scenario: a rolled-back cause sends nothing {#platform/FR-296/S2}
- **WHEN** a transaction queues a message and then rolls back
- **THEN** no message exists for its key, no delivery job runs, and the stub received no call

#### Scenario: one message per committed key, whatever the order {#platform/FR-296/S3}
- **WHEN** a generated sequence of queueings with repeated keys, rolled-back transactions and repeated delivery jobs runs
- **THEN** each key of a committed queueing has exactly one message and at most one accepted provider call, and each key queued only in rolled-back transactions has none

### Requirement: `platform/FR-297` - a transient failure is retried with growing pauses, a permanent one is not

A message SHALL count its attempts. After a failure the provider marks
retryable, the message SHALL wait and be attempted again, each pause
longer than the one before up to a ceiling, and never shorter than the
provider's `retry_after` when it names one; after the direction's attempt
limit it SHALL fail. A failure the provider marks permanent SHALL fail the
message after that attempt with no retry. A failed or rejected message
that a member queues again SHALL start a new count of attempts, and keep
its key.

#### Scenario: two timeouts, then accepted {#platform/FR-297/S1}
- **GIVEN** a stub that times out twice and then accepts
- **WHEN** a message is queued and its jobs run
- **THEN** the message is accepted after three attempts, the second pause is longer than the first, and the exchange log holds three entries for it

#### Scenario: a permanent refusal fails at once {#platform/FR-297/S2}
- **WHEN** the stub refuses a message as permanent ("invalid phone number")
- **THEN** the message is failed after one attempt with that reason, and no further attempt is scheduled

#### Scenario: requeue starts a new count {#platform/FR-297/S3}
- **GIVEN** a message failed after the direction's 8 attempts
- **WHEN** a member queues it again and the stub accepts
- **THEN** the message is accepted with an attempt count of 1, and its key is unchanged

### Requirement: `platform/FR-298` - a reply lost after sending is looked up before anything is sent again

When an attempt was made and its outcome never recorded (the process ended
or the reply was lost), the next attempt SHALL first ask the provider what
it knows of the message, when the provider can answer, and SHALL NOT send
again a message the provider has accepted. When the provider cannot
answer, a direction that declares at-least-once delivery SHALL send again
and mark the message as resent; a direction that declares that the outcome
must be known SHALL fail the message as "outcome unknown" and SHALL NOT
send again.

#### Scenario: the provider knows the message {#platform/FR-298/S1}
- **GIVEN** a message whose attempt called the stub, which accepted it, and whose job ended before recording the answer
- **WHEN** the next attempt runs and the stub's lookup answers accepted with external id `m-42`
- **THEN** the stub's send is not called again, and the message is accepted with external id `m-42`

#### Scenario: at least once, resent and marked {#platform/FR-298/S2}
- **GIVEN** the lost reply of S1, a stub with no lookup, and a direction declaring at-least-once delivery
- **WHEN** the next attempt runs
- **THEN** the stub's send is called again, the message is marked resent, and its exchange entry names the resend

#### Scenario: outcome required, not resent {#platform/FR-298/S3}
- **GIVEN** the lost reply of S1, a stub with no lookup, and a direction declaring that the outcome must be known
- **WHEN** the next attempt runs
- **THEN** the stub's send is not called again, and the message is failed as "outcome unknown"

### Requirement: `platform/FR-299` - an accepted message follows the provider's receipt to its end

A message the provider accepted SHALL keep the provider's receipt: its
external id, when it was accepted, and its parts. For a direction with a
poll schedule the platform SHALL ask the provider for the message's state
at the schedule's growing intervals, SHALL record when it last asked, and
SHALL move the message to delivered or rejected when the provider says so.
When the schedule ends without a final answer, the message SHALL stay
accepted and SHALL say the provider did not report a result.

#### Scenario: delivered later {#platform/FR-299/S1}
- **GIVEN** a direction polling at 1, 5 and 15 minutes, and a stub that accepts a message and reports it delivered 10 minutes later
- **WHEN** the poll jobs run
- **THEN** the message is accepted after the first and second polls and delivered after the third, with the time of the last poll recorded

#### Scenario: the schedule ends without an answer {#platform/FR-299/S2}
- **GIVEN** the direction of S1 and a stub that never reports a final state
- **WHEN** every poll of the schedule has run
- **THEN** the message stays accepted, says the provider did not report a result, and no further poll is scheduled

### Requirement: `platform/FR-300` - a message's end reaches the product once and changes nothing else

A message's state SHALL be kept apart from the record that caused it: a
provider's failure or rejection SHALL change only the message. When a
message reaches delivered, rejected, failed or cancelled, the handler the
product named when queueing it SHALL be called once with the message, after
that state commits; a handler that fails SHALL be retried and SHALL NOT
change the message's state.

#### Scenario: a rejection reaches the handler once {#platform/FR-300/S1}
- **GIVEN** a message queued from a fixture order with a fixture handler
- **WHEN** the stub rejects it, and the handler's first call raises
- **THEN** the message is rejected with the provider's answer, the handler has run to completion once with the rejected message, and the order and its version are unchanged

### Requirement: `platform/FR-301` - a paused connection holds its messages, and resuming sends them in order

A message whose connection is a draft or paused SHALL wait without
spending an attempt and without calling the provider. Activating or
resuming the connection SHALL send the messages that waited for it in the
order they were queued.

#### Scenario: nothing is spent while paused {#platform/FR-301/S1}
- **GIVEN** a paused mail connection
- **WHEN** three messages are queued for it and their jobs run
- **THEN** the stub received no call, and each message is queued with an attempt count of 0

#### Scenario: resume sends in queue order {#platform/FR-301/S2}
- **GIVEN** the three waiting messages of S1
- **WHEN** an owner resumes the connection with a passing check
- **THEN** the stub receives the three messages in the order they were queued, and each is accepted

### Requirement: `platform/FR-302` - a product sends with retries and receipts by one call

A product SHALL queue an outbound message with one call naming the
organization, the direction, the message and its key, optionally the
connection, the record it is about and a handler. The product SHALL write
no message storage, retry, backoff, lookup, polling or draining code. A
direction SHALL declare, or take the platform's defaults for, its delivery
guarantee, its attempt limit and its poll schedule.

#### Scenario: a fixture product delivers a product direction {#platform/FR-302/S1}
- **GIVEN** a fixture product declaring direction `:pager` with 3 attempts and no poll, and a provider whose stub fails once as retryable and then answers delivered
- **WHEN** the product queues a `:pager` message with a handler and the jobs run
- **THEN** the message is delivered on its second attempt, the handler ran once, and the product's code holds no call but the queueing
