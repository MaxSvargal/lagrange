# operators Specification

## Purpose
Who the platform's owners are to the platform: a staff identity kept apart from every customer identity, how it comes into being, what it may reach across tenants, and the audit trail its access leaves.

## Requirements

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

### Requirement: `operators/FR-002` — an operator comes into being only from the deployment, without a credential

An operator SHALL be created, disabled and re-enabled only by an operator command run against the deployment (a release command, or a mix task in dev). No web route SHALL create or re-enable one.

Creating an operator SHALL take an email and nothing else. It SHALL print a single-use enrollment link that expires within 24 hours; the operator sets their own credential through that link in the browser. No credential SHALL pass through the command's arguments, its environment or its output. In the same transaction, creating an operator SHALL link its house tenant and create its studio account (`operators/FR-010`). If either cannot be made, no operator SHALL exist.

A disabled operator SHALL be signed out of every session at once and SHALL NOT sign in until re-enabled. Disabling an operator SHALL also sign its studio account out of every studio session, and SHALL make every handoff link for it unusable (`operators/FR-011`). Re-enabling SHALL let a new handoff sign the studio account in again. Each create, disable, re-enable and enrollment SHALL write an audit entry.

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

#### Scenario: disabling ends the studio account's sessions too {#operators/FR-002/S4}

- **WHEN** an operator whose studio account holds a studio session is disabled
- **THEN** every token stored for the studio account is revoked
- **AND** a handoff minted for the operator before the disable signs nobody in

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

An operator SHALL sign in in one of two ways, each a complete sign-in on its own:

- a user-verified passkey (`operators/FR-014`), which proves possession of the authenticator and the person's verification on it together;
- a password and a current time-based one-time code (TOTP, RFC 6238), sent together, while password sign-in is enabled (`admin-console/FR-002`).

A password SHALL NOT sign an operator in without a current code, and a passkey whose assertion lacks user verification SHALL NOT sign an operator in at all.

A password enrollment SHALL set both a password of at least 12 characters and a TOTP secret, and SHALL succeed only when a code from that secret is confirmed. A code SHALL be accepted at most once. The TOTP secret SHALL be stored encrypted and SHALL never be shown again after enrollment.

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

#### Scenario: a verified passkey signs the operator in alone {#operators/FR-006/S4}

- **WHEN** an enabled operator picks a registered passkey at admin sign-in and verifies on the authenticator
- **THEN** a session is created without a password or a code

### Requirement: `operators/FR-007` — sign-in is throttled, and every attempt is audited

Five failed sign-ins in a row for one operator SHALL lock that operator's sign-in for 15 minutes, during which even correct credentials SHALL be refused. A successful sign-in SHALL reset the count. A sign-in refused for a wrong password, a wrong code, a lock or an unknown email SHALL look the same to the person signing in.

A passkey attempt SHALL count the same way when it names an operator: an assertion for a credential the operator holds that fails to verify, lacks user verification, or arrives while the operator is locked SHALL be a failed sign-in for that operator, and a passkey sign-in that succeeds SHALL reset the count. While the operator is locked, a valid passkey SHALL be refused too. An assertion for a credential no operator holds names nobody, SHALL count against no operator, and SHALL look the same as every other refusal. An assertion refused before its signature is checked names nobody either: one that is malformed, answers a challenge not issued to that browser or already used or expired, or whose user handle names another identity.

Every successful sign-in, failed sign-in and lock SHALL write an audit entry naming the operator, and an entry for a passkey attempt SHALL say it was a passkey.

#### Scenario: a locked operator is refused until the lock expires {#operators/FR-007/S1}

- **WHEN** five sign-ins in a row fail, and the right password and code are then sent
- **THEN** the sign-in is refused until 15 minutes have passed, and is accepted after

#### Scenario: attempts are audited and refusals look alike {#operators/FR-007/S2}

- **WHEN** an operator signs in once with a wrong password and once correctly, and an unknown email signs in
- **THEN** the log holds one failed and one successful sign-in for that operator
- **AND** the unknown email and the wrong password are refused with the same error

#### Scenario: passkey and password failures lock together {#operators/FR-007/S3}

- **WHEN** an operator fails three password sign-ins and then two passkey assertions for their own credential, and then picks a valid passkey
- **THEN** the valid passkey is refused until 15 minutes have passed
- **AND** the audit log holds the passkey failures, marked as passkey attempts, and the lock

#### Scenario: an unknown passkey locks nobody {#operators/FR-007/S4}

- **WHEN** five assertions are posted for credentials no operator holds
- **THEN** no operator's count changes and every answer matches a refused password sign-in

### Requirement: `operators/FR-008` — sensitive actions need a second factor entered in the last 10 minutes

An action marked sensitive (one that moves money, or ends or restricts a tenant's or a person's service) SHALL be refused to an operator who has not confirmed a second factor in the last 10 minutes. A second factor is a current TOTP code or a user-verified assertion from one of the operator's own passkeys, answering a challenge issued for that step-up. The requirement SHALL be enforced by the action's own policy, not by the page.

The step-up prompt SHALL offer the operator's passkey when they have one, and a code field when they have a TOTP secret. A failed passkey step-up SHALL count toward the lock exactly as a wrong step-up code does (`operators/FR-009`).

#### Scenario: a stale confirmation is refused {#operators/FR-008/S1}

- **WHEN** an operator's last confirmed code is older than 10 minutes, or there is none, and they call a sensitive action
- **THEN** it is refused; after confirming a current code, it is allowed

#### Scenario: a passkey confirms a step-up {#operators/FR-008/S2}

- **WHEN** an operator with no recent step-up verifies with their own passkey at the step-up prompt and then calls a sensitive action
- **THEN** the action is allowed

#### Scenario: another operator's passkey confirms nothing {#operators/FR-008/S3}

- **WHEN** a step-up assertion is made with a passkey that belongs to a different operator than the one signed in
- **THEN** the step-up is refused and the sensitive action stays refused

### Requirement: `operators/FR-009` — a step-up code is guessed no more often than a sign-in code, and belongs to the operator who entered it

A wrong step-up code SHALL count as a failed attempt toward the same lock as a failed sign-in (`operators/FR-007`): five failures in a row, of either kind, SHALL lock the operator for 15 minutes. While the operator is locked, a step-up SHALL be refused even with a current code, and the operator SHALL be told to wait rather than that the code is wrong. Each refused step-up code SHALL write an audit entry naming the operator, and the lock SHALL write one when it is set.

A confirmed step-up SHALL count only for the operator who confirmed it. Signing in SHALL start with no step-up, and a session whose operator no longer authenticates SHALL keep none.

#### Scenario: five wrong step-up codes lock the operator {#operators/FR-009/S1}

- **WHEN** a signed-in operator enters five wrong step-up codes in a row
- **THEN** a current code is refused at step-up and at sign-in until 15 minutes have passed
- **AND** the audit log holds five refused step-ups and one lock for that operator

#### Scenario: sign-in and step-up failures count together {#operators/FR-009/S2}

- **WHEN** an operator fails sign-in three times and then enters two wrong step-up codes
- **THEN** the operator is locked

#### Scenario: a step-up does not pass to the next operator in the browser {#operators/FR-009/S3}

- **WHEN** a session carries one operator's fresh step-up and another operator signs in with it
- **THEN** the second operator is asked for a code before a sensitive action

### Requirement: `operators/FR-010` — an operator has one studio account, a member of its house tenant and of nothing else

Every operator SHALL have exactly one studio account: a studio user linked to that operator, created by the platform together with the operator. Operators that already exist SHALL get theirs from an idempotent backfill command.

The studio account SHALL be a member of the operator's house tenant (the tenant its `house_tenant_id` names) and of no other organization. It SHALL have no password. Its address SHALL be a reserved address that cannot receive mail, so that it never collides with a customer who shares the operator's email.

The studio account SHALL be entered only through a handoff from the admin app (`operators/FR-011`). Templates the operator edits SHALL live in that house tenant: their projects, conversations, runs, assets and metering are the house tenant's (`operators/FR-005`).

#### Scenario: creating an operator creates its studio account {#operators/FR-010/S1}

- **WHEN** an operator is created for an email that a customer user already holds
- **THEN** the operator has a studio account linked to it, with no password and an address other than that email
- **AND** the account's only membership is in the operator's house tenant
- **AND** the customer user with that email is unchanged

#### Scenario: the backfill gives each existing operator one account {#operators/FR-010/S2}

- **WHEN** the backfill runs twice over operators that have no studio account
- **THEN** each operator has exactly one studio account, a member of its house tenant

### Requirement: `operators/FR-011` — "Edit in studio" signs the browser into the operator's studio account with a one-time token

An enabled, signed-in operator SHALL be able to ask the admin app for a handoff to a template. The handoff SHALL be a studio-origin address carrying a signed token. The token SHALL be bound to the operator's studio account and to that template. It SHALL expire within 60 seconds and SHALL be accepted at most once. Minting a handoff SHALL write an audit entry naming the operator and the template.

When the studio origin accepts the token, it SHALL:

- replace whatever studio session the browser held, so the browser is signed in as the studio account and no one else;
- bind the session to the operator's house tenant;
- open the template for editing (`studio/FR-276`).

The address with the token SHALL leave no referrer.

A token that is spent, expired, forged, or minted for an operator who has since been disabled SHALL sign no one in and SHALL leave any existing session untouched. The page it shows SHALL tell the operator to start again from the admin.

#### Scenario: a handoff signs in as the studio account and opens the template {#operators/FR-011/S1}

- **WHEN** a browser signed into the studio as a customer follows a fresh handoff for a template
- **THEN** the browser's session is the operator's studio account, bound to the house tenant
- **AND** it lands on the studio conversation that edits that template

#### Scenario: a handoff works once {#operators/FR-011/S2}

- **WHEN** a handoff that was already used, or one older than 60 seconds, is followed
- **THEN** no one is signed in by it, and the page says to start again from the admin

### Requirement: `operators/FR-012` — an operator grants and revokes operator permissions from the admin

The admin SHALL show, to every operator, each operator's email and every
permission flag the operator record carries, with whether that operator holds
it. An operator who holds a permission SHALL be able to grant it to, or revoke
it from, any operator from that panel; an operator who does not hold it SHALL
see the panel read only, and a grant or revoke it sends anyway SHALL be
refused and change nothing. A grant or revoke SHALL require a second factor
confirmed in the last 10 minutes, asking for a code first instead of failing,
and SHALL ask why. Each grant or revoke SHALL leave one audit entry naming the
acting operator, the operator acted on, the permission and the reason. The
deployment's commands SHALL keep granting and revoking as before.

#### Scenario: a permitted operator grants a permission {#operators/FR-012/S1}

- **WHEN** an operator holding the agent-configuration permission, with a
  fresh second factor, grants it to another operator with a reason
- **THEN** the other operator holds the permission
- **AND** one audit entry names the acting operator, the other operator as
  target, the action and the reason

#### Scenario: an operator without the permission cannot change it {#operators/FR-012/S2}

- **WHEN** an operator who does not hold the agent-configuration permission
  opens the panel and sends a grant for another operator
- **THEN** the panel shows every operator's permissions with no grant or
  revoke control
- **AND** the other operator's permission is unchanged

#### Scenario: a stale second factor asks for a code first {#operators/FR-012/S3}

- **WHEN** a permitted operator whose last code is older than 10 minutes
  revokes a permission
- **THEN** the admin asks for a code and changes nothing until a valid code
  is given
- **AND** after a valid code the revoke runs

### Requirement: `operators/FR-013` — a mix task that starts the application runs headless

A mix task that starts the application to do its work SHALL open no
endpoint listener and SHALL run no background job queue or plugin, so it runs
while the application's server is running on the same host. A task whose job
is to serve SHALL be unaffected.

#### Scenario: the headless requirement turns listeners and queues off {#operators/FR-013/S1}

- **WHEN** the headless requirement runs over a configuration that sets an
  endpoint's `server` to true and an Oban instance with queues and plugins
- **THEN** that endpoint's `server` is false and Oban's queues and plugins
  are off
- **AND** every mix task that starts the application lists the headless
  requirement before starting it

### Requirement: `operators/FR-014` — an operator enrolls, signs in and steps up with a passkey bound to the admin host

An operator SHALL be able to register a passkey in two places:

- from an enrollment link (`operators/FR-002`), as the operator's first credential, in place of a password and TOTP secret;
- from their own page while signed in, after a step-up in the last 10 minutes (`operators/FR-008`).

Every operator passkey ceremony SHALL require user verification (`userVerification: "required"`), and an assertion or registration whose authenticator did not verify the person SHALL be refused. Registration SHALL use a discoverable credential, SHALL exclude the operator's existing credentials, and SHALL ask for no attestation. The relying-party id SHALL be the admin host, never a parent domain of it, and only the admin origin SHALL be accepted. A studio passkey SHALL NOT sign anyone into the admin, and an admin passkey SHALL NOT sign anyone into the studio (`operators/FR-001`).

A challenge SHALL be accepted at most once and only within 5 minutes of being issued. An enrollment that registers a passkey SHALL use up the enrollment link, as a password enrollment does, and SHALL write the enrollment audit entry.

An operator SHALL be able to list, rename and remove their own passkeys, and no other operator's. Removing a passkey SHALL require a step-up in the last 10 minutes and SHALL write an audit entry. Removing the operator's last credential SHALL be refused when password sign-in is off or the operator has no password, because it would leave the operator no way in. The refusal SHALL say so. Two removals for one operator made at once SHALL be decided one after the other, so together they cannot remove the last way in.

A signature counter that goes backwards SHALL NOT refuse a sign-in or a step-up, because synced passkeys report no counter. It SHALL be logged and SHALL write an audit entry for the operator.

Disabling an operator (`operators/FR-002`) SHALL leave their passkeys stored but SHALL refuse them until the operator is re-enabled. Re-enabling issues a new enrollment link, which MAY register a further passkey.

#### Scenario: enrollment with a passkey admits the operator with the password flag off {#operators/FR-014/S1}

- **WHEN** password sign-in is off, an operator follows their enrollment link and registers a user-verified passkey
- **THEN** the link no longer works, an enrollment audit entry exists, and the operator signs in with that passkey

#### Scenario: an unverified assertion is refused {#operators/FR-014/S2}

- **WHEN** an operator's assertion arrives with the user-verified flag unset
- **THEN** no session is created and the attempt counts as a failed sign-in (`operators/FR-007`)

#### Scenario: a studio passkey does not reach the admin {#operators/FR-014/S3}

- **WHEN** an assertion signed for the studio's relying-party id is posted to the admin sign-in
- **THEN** no session is created

#### Scenario: a disabled operator's passkey is refused {#operators/FR-014/S4}

- **WHEN** a disabled operator picks their passkey at admin sign-in
- **THEN** no session is created, and the answer is the one an unknown passkey gets

#### Scenario: the last way in cannot be removed {#operators/FR-014/S5}

- **WHEN** password sign-in is off and an operator with one passkey asks to remove it
- **THEN** the removal is refused with a reason, and the passkey still signs them in

#### Scenario: adding a passkey needs a fresh step-up {#operators/FR-014/S6}

- **WHEN** a signed-in operator whose last step-up is older than 10 minutes asks to add a passkey
- **THEN** they are asked to step up first, and no passkey is added until they do

### Requirement: `operators/FR-018` — a password sign-in that arrives without its code is a failed sign-in

A password sign-in whose second-factor code is absent, null or blank SHALL be refused as a wrong code is: it SHALL count toward the five failures that lock the operator (`operators/FR-007`), SHALL write a `sign_in_failed` audit entry naming the operator, and SHALL look the same to the person signing in as every other refusal. Such an attempt for an email no operator holds SHALL count against nobody.

#### Scenario: five attempts without a code lock the operator {#operators/FR-018/S1}

- **WHEN** five password sign-ins for one operator arrive with the code null, or with no code field at all
- **THEN** the operator is locked for 15 minutes
- **AND** the right password and a valid code are refused until the lock expires

#### Scenario: each attempt is audited and refused as a wrong code is {#operators/FR-018/S2}

- **WHEN** an operator's password sign-in arrives with a wrong code, with a null code and with no code field
- **THEN** the log holds three `sign_in_failed` entries naming that operator
- **AND** the three refusals have the same error and message
- **AND** a sign-in for an unknown email with no code changes no operator's count

### Requirement: `operators/FR-019` — an operator's work on a capture leaves an audit entry

An operator starting a capture, retrying a failed one, abandoning one, saving a reviewed one, changing its proposed meta or removing its agent output SHALL leave one audit entry naming the operator, the action, the capture and its tenant, in the same transaction as the write (`operators/FR-004`). The stage workers' own transitions and the retention sweep act for no operator and SHALL NOT leave an entry.

#### Scenario: a start leaves an entry {#operators/FR-019/S1}

- **WHEN** an operator starts a capture
- **THEN** exactly one entry names that operator, `start`, the capture and the operator's house tenant

#### Scenario: an operator's later action on the capture leaves an entry {#operators/FR-019/S2}

- **WHEN** an operator abandons a capture, retries a failed one, changes the proposed meta of one under review, or removes its agent output
- **THEN** each of those leaves one entry naming that action and the capture
- **AND** saving a capture is an audited write

#### Scenario: a worker's transition leaves none {#operators/FR-019/S3}

- **WHEN** the stage workers move a capture through its stages and the retention sweep removes its agent output
- **THEN** the log holds the start entry and nothing else for that capture

### Requirement: `operators/FR-020` — every admin page of one tenant's record records the read

An operator opening an admin page that shows one record belonging to a tenant SHALL record the operator, the page and the tenant, once per operator, page and tenant per hour (`operators/FR-004`), whichever screen shows it: the record is recorded by the base every admin resource screen is built on, so a screen added later is recorded without asking. A page of a record no tenant owns SHALL NOT be recorded as a tenant read. Opening the audit log, its list or the page of one of its entries SHALL be recorded the same way, with no tenant named.

#### Scenario: a subscription's page records the read {#operators/FR-020/S1}

- **WHEN** an operator opens the page of a customer tenant's subscription
- **THEN** one `read` entry names the operator, that page and the subscription's tenant

#### Scenario: a reopened page records nothing more {#operators/FR-020/S2}

- **WHEN** the operator opens the same page again within the hour, and then another tenant's subscription
- **THEN** the first page has one entry, and the other subscription has its own

#### Scenario: a record no tenant owns is not a tenant read {#operators/FR-020/S3}

- **WHEN** an operator opens the page of a plan
- **THEN** no `read` entry is written

#### Scenario: opening the audit log records the read {#operators/FR-020/S4}

- **WHEN** an operator opens the audit log
- **THEN** one `read` entry names the operator and the log's page, with no tenant, and a second opening within the hour adds none

#### Scenario: opening one entry's page records the read {#operators/FR-020/S5}

- **WHEN** an operator opens the page of one audit entry
- **THEN** one `read` entry names the operator and that page, with no tenant

### Requirement: `operators/FR-017` — a disabled operator's open page stops working, whichever process disabled them

An open admin page SHALL end when its operator is disabled or its token is revoked, and SHALL NOT depend on a message from the process that ran the command: the command runs in a process of its own, and the page may be served by another node. The page SHALL re-read the operator's standing on every event it receives and, with no event, within 30 seconds. A page that finds the operator disabled or its token revoked SHALL leave for sign-in without carrying out the event it was asked to.

An actor check that admits an operator SHALL read that operator's row at the time it is asked, so an operator loaded before a disable passes no policy after it, in the admin or anywhere else.

#### Scenario: the next event leaves for sign-in {#operators/FR-017/S1}

- **WHEN** an operator has an admin page open, the operator is disabled from another process, and the page then receives an event
- **THEN** the page leaves for sign-in and the event changes nothing
- **AND** a new request with the same session is treated as signed out

#### Scenario: an idle page leaves on its own {#operators/FR-017/S2}

- **WHEN** an operator has an admin page open, the operator is disabled from another process, and the page receives no event
- **THEN** the page leaves for sign-in within the re-check interval

#### Scenario: an operator loaded before the disable passes no policy {#operators/FR-017/S3}

- **WHEN** an operator is disabled after an actor was loaded for it
- **THEN** that actor is refused where an operator is admitted
- **AND** an actor that names no operator row is refused likewise

### Requirement: `operators/FR-015` — re-enabling an operator issues an enrollment link that works, and retires the old credential

Re-enabling an operator SHALL return it to the state of an operator that has not enrolled: no password, no second factor, no unspent code, no lock, no failed count. The link the command prints SHALL open the enrollment form (`operators/FR-002`), and enrolling through it SHALL sign the operator in as a new operator does. From the moment of re-enabling, the old password and the old authenticator SHALL sign nobody in, and a session or an earlier link that existed before it SHALL NOT work.

This is the recovery for a lost authenticator that `operators/FR-006` names.

#### Scenario: the printed link enrolls a new password and authenticator {#operators/FR-015/S1}

- **WHEN** an enrolled operator is disabled and re-enabled, and the printed link is opened
- **THEN** the enrollment form is shown, and a password with a code from the new secret enrolls the operator
- **AND** the operator then signs in with that password and a code from the new secret

#### Scenario: the old credential is dead from the re-enable {#operators/FR-015/S2}

- **WHEN** an operator is re-enabled and signs in with the old password and a valid code from the old authenticator
- **THEN** no session is created
- **AND** after the new enrollment the old authenticator still signs nobody in

### Requirement: `operators/FR-016` — an operator's studio account is a member of the house tenant whenever it is used

An operator's studio account SHALL be a member of the operator's house tenant at the time a handoff is minted for it and when the backfill runs (`operators/FR-010`, `operators/FR-011`). A membership that is missing SHALL be put back there, without a person's action, and the backfill SHALL say how many it put back. Putting it back SHALL NOT admit any account that is not an operator's studio account to the house tenant.

#### Scenario: a handoff restores the membership {#operators/FR-016/S1}

- **WHEN** the studio account of an operator has been removed from the house tenant and a handoff is minted for that operator
- **THEN** the studio account is a member of the house tenant again
- **AND** an operator whose account never lost the membership is unchanged

#### Scenario: the backfill restores it and counts it {#operators/FR-016/S2}

- **WHEN** the studio backfill runs while an operator's studio account is outside the house tenant
- **THEN** the account is a member again and the command's output names how many memberships it restored
- **AND** a second run restores none and says nothing of it
