## ADDED Requirements

### Requirement: `accounts/FR-085` - the relay adapter's answers are the platform's delivery verdicts

`Lagrange.Mailer.Relay` SHALL send through the SMTP relay its config
names, with a login, and SHALL answer as the platform's other mail
adapter does: a message the relay accepted for every recipient is
sent; a permanent refusal (a 5xx reply to the sender, a recipient or
the data) SHALL be a refusal carrying the reply code and text, so that
it is not retried (`accounts/FR-009`); a temporary refusal (a 4xx
reply), a refused or dropped connection and a timeout SHALL be
unreachable, so that the message stays due and is retried. The login's
password SHALL appear in no log line, error or verdict. A production
boot configured for the relay adapter with no password SHALL stop,
naming the variable; another environment SHALL log the same message
and continue.

#### Scenario: the relay accepts {#accounts/FR-085/S1}
- **GIVEN** a relay stub that accepts the login, the sender and the recipient
- **WHEN** an identity message is delivered through the adapter
- **THEN** the adapter answers sent, and the stub received the message once with the configured login

#### Scenario: the relay refuses for good {#accounts/FR-085/S2}
- **GIVEN** a relay stub that answers `550 5.1.1` to the recipient
- **WHEN** the message is delivered
- **THEN** the adapter answers refused with `550` and the reply text, the job is not retried, and no log line holds the password

#### Scenario: the relay is away or busy {#accounts/FR-085/S3}
- **GIVEN** a relay stub that answers `451 4.3.0` to the data, and then no stub listening
- **WHEN** the message is delivered each time
- **THEN** the adapter answers unreachable both times, and the message stays due

#### Scenario: production without the password {#accounts/FR-085/S4}
- **GIVEN** a production release configured for `Lagrange.Mailer.Relay` with no `LAGRANGE_MAIL_RELAY_PASSWORD`
- **WHEN** it boots
- **THEN** the boot stops naming `LAGRANGE_MAIL_RELAY_PASSWORD`
