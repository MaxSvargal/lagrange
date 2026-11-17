## MODIFIED Requirements

### Requirement: `operators/FR-001` — an operator is not a customer, and no customer path reaches an operator

An operator SHALL be an identity of its own, unrelated to any customer user. The same email MAY belong to an operator and to a customer user, and the two SHALL share no credential, session, token or membership.

No customer-facing flow SHALL create, sign in, recover or change an operator: not registration, password reset, magic link, invitation nor remember-me. An operator's session SHALL be accepted only by the admin app, and a customer session SHALL NOT be accepted there.

An operator's studio account (`operators/FR-010`) SHALL NOT be the operator. It is a separate studio identity that the platform creates and links to the operator, and it SHALL carry no credential of the operator's. An admin session SHALL NOT be accepted by the studio, and the studio account's session SHALL NOT be accepted by the admin app.

#### Scenario: a customer reset does not touch the operator with the same email {#operators/FR-001/S1}

- **WHEN** a customer user and an operator share an email, and a password reset is requested from the customer app for that email
- **THEN** only the customer user's reset is issued
- **AND** the operator's credential and sessions are unchanged

#### Scenario: a customer session is refused by the admin app {#operators/FR-001/S2}

- **WHEN** a request to the admin app carries a valid customer-app session
- **THEN** the admin app treats the request as signed out
