## ADDED Requirements

### Requirement: `sandbox/FR-1565` - an application submits mail to the platform by standard SMTP names

On a host that sends mail (`deployment/FR-364`), every environment of a
project SHALL receive `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`,
`SMTP_PASSWORD`, `MAIL_FROM` and `MAIL_REPLY_TO`, naming the platform's
submission gate and a login of that project. The gate SHALL accept only
that project's login, SHALL write one outcome row per message, and SHALL
forward an accepted message through the relay adapter of
`accounts/FR-085`.

#### Scenario: a message reaches the relay and is recorded {#sandbox/FR-1565/S1}
- **GIVEN** project A's environment with the SMTP names delivered
- **WHEN** the application sends one message with Swoosh's SMTP adapter using those names
- **THEN** the relay adapter receives the message once
- **AND** project A has one outcome row `sent` naming the recipient count and no address

#### Scenario: another project's login is refused {#sandbox/FR-1565/S2}
- **GIVEN** projects A and B
- **WHEN** a client logs in with B's login and sends a message for A
- **THEN** the gate answers 535 and nothing reaches the relay

### Requirement: `sandbox/FR-1566` - mail over the month's cap is held, not refused

The gate SHALL count a project's messages per calendar month against
`MAIL_MONTHLY_MESSAGES`. A message over the count SHALL be accepted from
the application with outcome `held`. Held messages SHALL be sent oldest
first when the month turns or the cap is raised, and SHALL become
`expired` after 7 days held. A relay refusal SHALL be `refused` with the
relay's reply line, and a transient failure after the adapter's retries
SHALL be `failed`.

#### Scenario: the message over the cap is held {#sandbox/FR-1566/S1}
- **GIVEN** a project with `MAIL_MONTHLY_MESSAGES=2` that sent 2 messages this month
- **WHEN** the application sends a third
- **THEN** the application's send succeeds
- **AND** the third has outcome `held` and the relay has received 2

#### Scenario: held mail leaves when the month turns {#sandbox/FR-1566/S2}
- **GIVEN** the held message of S1 and a later held message
- **WHEN** the clock reaches the first day of the next month
- **THEN** both are sent, the older first, and both rows read `sent`

#### Scenario: held mail expires after 7 days {#sandbox/FR-1566/S3}
- **GIVEN** a message held on day 20 of a month with 31 days
- **WHEN** the clock reaches day 27 with the cap unchanged
- **THEN** its row reads `expired` and the relay never received it

### Requirement: `sandbox/FR-1567` - the product names a project's sender

The hosting extension SHALL accept an optional `mail_sender/1` that
returns a project's display name, sending address and reply-to. The gate
SHALL send each message from that address. With no callback, or a `nil`
answer, the sender SHALL be the project's name at the platform's
application mail domain with the owner's address as reply-to.

#### Scenario: the callback's sender is used {#sandbox/FR-1567/S1}
- **GIVEN** an extension whose `mail_sender/1` answers `%{name: "Bakery", address: "bakery@apps.example.test", reply_to: "owner@example.test"}`
- **WHEN** the application sends a message
- **THEN** the relay receives it from `Bakery <bakery@apps.example.test>` with that reply-to

#### Scenario: a foreign From is replaced {#sandbox/FR-1567/S2}
- **GIVEN** the extension of S1
- **WHEN** the application sends a message from `ceo@bank.example`
- **THEN** the relay receives it from `bakery@apps.example.test`, and the outcome row is `sent`
