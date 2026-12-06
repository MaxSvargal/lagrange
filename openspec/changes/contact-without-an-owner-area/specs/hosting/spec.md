## ADDED Requirements

### Requirement: `sandbox/FR-1578` - the mail gate keeps the application's own Reply-To

The submission gate SHALL keep a `Reply-To` header an application set
on a message, and SHALL set the project's reply-to only on a message
that has none. The `From` rewrite of the project's sender SHALL apply
either way.

#### Scenario: the application's Reply-To survives the gate {#sandbox/FR-1578/S1}
- **GIVEN** a project whose sender has the reply-to `owner@example.test`
- **WHEN** the application sends a message with `Reply-To: ada@example.com`
- **THEN** the relay receives it with `Reply-To: ada@example.com` only, and from the project's sender

#### Scenario: a message with no Reply-To gets the project's {#sandbox/FR-1578/S2}
- **GIVEN** the project of S1
- **WHEN** the application sends a message with no `Reply-To`
- **THEN** the relay receives it with `Reply-To: owner@example.test`
