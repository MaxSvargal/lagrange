# operators Specification

## Purpose
Who the platform's owners are to the platform: a staff identity kept apart from every customer identity, how it comes into being, what it may reach across tenants, and the audit trail its access leaves.

## Requirements

### Requirement: `operators/FR-001` — an operator is not a customer, and no customer path reaches an operator

An operator SHALL be an identity of its own, unrelated to any customer user. The same email MAY belong to an operator and to a customer user, and the two SHALL share no credential, session, token or membership.

No customer-facing flow SHALL create, sign in, recover or change an operator: not registration, password reset, magic link, invitation, email-domain claim nor remember-me. An operator's session SHALL be accepted only by the admin app, and a customer session SHALL NOT be accepted there.

#### Scenario: a customer reset does not touch the operator with the same email {#operators/FR-001/S1}

- **WHEN** a customer user and an operator share an email, and a password reset is requested from the customer app for that email
- **THEN** only the customer user's reset is issued
- **AND** the operator's credential and sessions are unchanged

#### Scenario: a customer session is refused by the admin app {#operators/FR-001/S2}

- **WHEN** a request to the admin app carries a valid customer-app session
- **THEN** the admin app treats the request as signed out

### Requirement: `operators/FR-002` — an operator comes into being only from the deployment, without a credential

An operator SHALL be created, disabled and re-enabled only by an operator command run against the deployment (a release command, or a mix task in dev). No web route SHALL create or re-enable one.

Creating an operator SHALL take an email and nothing else. It SHALL print a single-use enrollment link that expires within 24 hours; the operator sets their own credential through that link in the browser. No credential SHALL pass through the command's arguments, its environment or its output.

A disabled operator SHALL be signed out of every session at once and SHALL NOT sign in until re-enabled. Each create, disable, re-enable and enrollment SHALL write an audit entry.

#### Scenario: creating an operator prints a link, not a password {#operators/FR-002/S1}

- **WHEN** the operator command creates an operator for an email
- **THEN** the output holds one enrollment link and no password
- **AND** the operator cannot sign in until the link is used to set a credential

#### Scenario: an enrollment link works once {#operators/FR-002/S2}

- **WHEN** an enrollment link that was already used, or is older than 24 hours, is opened
- **THEN** it is refused, and no credential changes

#### Scenario: disabling ends live sessions {#operators/FR-002/S3}

- **WHEN** an operator with an open admin session is disabled
- **THEN** that session's next request is treated as signed out

### Requirement: `operators/FR-003` — the operator bypass matches the kind of actor, never a key on it

A resource that adopts operator access SHALL authorize an actor that is an operator, as the platform-admin bypass authorizes a system actor (`tenancy/FR-006`). Whether an actor is an operator SHALL be decided by what kind of record it is, never by a field or key the actor carries. A map, a customer user or any other record carrying an `operator` or `platform_admin?` key SHALL NOT pass the operator bypass.

A disabled operator SHALL NOT pass it.

#### Scenario: a forged map is not an operator {#operators/FR-003/S1}

- **WHEN** an action on a resource that adopts operator access is called with a map actor carrying every field an operator carries
- **THEN** the operator bypass does not authorize it

#### Scenario: an operator reads across tenants {#operators/FR-003/S2}

- **WHEN** an enabled operator reads a resource that adopts operator access
- **THEN** records of every tenant are returned

### Requirement: `operators/FR-004` — every operator read of tenant data and every operator write leaves an audit entry

Every operator write SHALL record the operator, the action, the target record and the target's tenant, in the same transaction as the write. A write whose audit entry cannot be written SHALL NOT happen.

Every operator write SHALL carry a reason, and a write without one SHALL be refused before it changes anything.

An operator opening a page that shows one tenant's records SHALL record the operator, the page and the tenant, at most once per operator, page and tenant per hour. Lists across tenants are not recorded per row.

Audit entries SHALL be append-only: no action, screen or database statement SHALL change or remove one. Operators SHALL be able to read the log in the admin app.

#### Scenario: a write and its audit entry commit together {#operators/FR-004/S1}

- **WHEN** an operator write succeeds
- **THEN** exactly one audit entry names that operator, action, record and tenant

#### Scenario: a failed audit write stops the operator's write {#operators/FR-004/S2}

- **WHEN** the audit entry for an operator write fails to insert
- **THEN** the write is rolled back

#### Scenario: an operator write without a reason is refused {#operators/FR-004/S3}

- **WHEN** an operator write carries no reason, or a blank one
- **THEN** it is refused, and the record is unchanged

#### Scenario: an audit entry cannot be changed or removed {#operators/FR-004/S4}

- **WHEN** an update or a delete of an audit entry reaches the database
- **THEN** the database refuses it, and the entry is unchanged

### Requirement: `operators/FR-005` — operator-started work belongs to the house tenant

Work an operator starts that needs a tenant (an agent run, a stored asset, metered consumption) SHALL run as the house tenant, through the same admission, metering and storage paths a customer tenant uses. It SHALL NOT run under any customer tenant, and it SHALL NOT bypass admission or metering because an operator started it.

The house tenant SHALL NOT be offboarded, suspended or billed, and SHALL be shown as the platform's own wherever tenants are listed.

#### Scenario: an operator's run is metered to the house tenant {#operators/FR-005/S1}

- **WHEN** an operator starts work that calls a model
- **THEN** the consumption is recorded against the house tenant

#### Scenario: the house tenant cannot be suspended {#operators/FR-005/S2}

- **WHEN** suspension or offboarding is requested for the house tenant
- **THEN** it is refused

#### Scenario: an operator cannot start work in a customer tenant {#operators/FR-005/S3}

- **WHEN** an operator admits a run under a tenant that is not the house tenant
- **THEN** the admission is refused, and no run exists

### Requirement: `operators/FR-006` — an operator signs in with a password and a second factor, every time

Enrollment SHALL set both a password of at least 12 characters and a time-based one-time code (TOTP, RFC 6238) secret, and SHALL succeed only when a code from that secret is confirmed. Every sign-in SHALL require the password and a current code together. A code SHALL be accepted at most once. The TOTP secret SHALL be stored encrypted and SHALL never be shown again after enrollment.

A lost authenticator SHALL be recovered only from the deployment, by disabling and re-enabling the operator, which issues a new enrollment link.

#### Scenario: a password without a valid code signs nobody in {#operators/FR-006/S1}

- **WHEN** an operator signs in with the right password and a wrong or missing code
- **THEN** no session is created

#### Scenario: a code works once {#operators/FR-006/S2}

- **WHEN** a code that already signed the operator in is used again
- **THEN** it is refused

#### Scenario: enrollment needs a confirmed code {#operators/FR-006/S3}

- **WHEN** an enrollment link is followed with a password but a wrong code for the new secret
- **THEN** enrollment is refused, the operator still has no password, and the link still works

### Requirement: `operators/FR-007` — sign-in is throttled, and every attempt is audited

Five failed sign-ins in a row for one operator SHALL lock that operator's sign-in for 15 minutes, during which even correct credentials SHALL be refused. A successful sign-in SHALL reset the count. A sign-in refused for a wrong password, a wrong code, a lock or an unknown email SHALL look the same to the person signing in.

Every successful sign-in, failed sign-in and lock SHALL write an audit entry naming the operator.

#### Scenario: a locked operator is refused until the lock expires {#operators/FR-007/S1}

- **WHEN** five sign-ins in a row fail, and the right password and code are then sent
- **THEN** the sign-in is refused until 15 minutes have passed, and is accepted after

#### Scenario: attempts are audited and refusals look alike {#operators/FR-007/S2}

- **WHEN** an operator signs in once with a wrong password and once correctly, and an unknown email signs in
- **THEN** the log holds one failed and one successful sign-in for that operator
- **AND** the unknown email and the wrong password are refused with the same error

### Requirement: `operators/FR-008` — sensitive actions need a second factor entered in the last 10 minutes

An action marked sensitive (one that moves money, or ends or restricts a tenant's or a person's service) SHALL be refused to an operator who has not confirmed a current code in the last 10 minutes. The requirement SHALL be enforced by the action's own policy, not by the page.

#### Scenario: a stale confirmation is refused {#operators/FR-008/S1}

- **WHEN** an operator's last confirmed code is older than 10 minutes, or there is none, and they call a sensitive action
- **THEN** it is refused; after confirming a current code, it is allowed
