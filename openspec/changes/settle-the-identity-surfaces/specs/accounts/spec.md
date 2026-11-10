## MODIFIED Requirements

### Requirement: `accounts/FR-025` — an identity form says what it refused, under the field it is about

A refused registration, sign-in or reset MUST say what was wrong, in words a
person can act on, next to the field it is about. It MUST NOT answer every
refusal with one sentence: a person told "Incorrect email or password" after
typing two passwords that differ has been told nothing they can fix.

The wording MUST be the same whether the form was checked over the socket or
posted without JavaScript.

A sign-in whose address or password is wrong MUST NOT say which of the two it
was, so that the refusal does not reveal whether an address has an account.

An address that is not an email address MUST be refused at registration
before an account is created or any mail is sent.

The right password for an address that has not been confirmed MUST NOT start
a session and MUST NOT end at a bare refusal. The surface MUST wait for that
address as it does after registering (`studio/FR-211`) and say that the
address must be confirmed first. It MUST NOT mail anything by itself: a new
link is sent only when the person asks for one (`accounts/FR-083`).

#### Scenario: passwords that differ are said to differ {#accounts/FR-025/S1}
- **WHEN** a visitor registers with a confirmation that differs from the password
- **THEN** the form says, under the confirmation field, that the passwords do not match

#### Scenario: a short password is said to be short {#accounts/FR-025/S2}
- **WHEN** a visitor registers with a password shorter than the minimum length
- **THEN** the form says, under the password field, how long a password must be

#### Scenario: an address that is not one is refused before any mail {#accounts/FR-025/S3}
- **WHEN** a visitor registers with an address that has no `@`
- **THEN** the form says, under the address field, that it is not an email
  address, no account exists for it, and no mail is sent to it

#### Scenario: a taken address says to sign in {#accounts/FR-025/S4}
- **WHEN** a visitor registers with an address that already has an account
- **THEN** the form says, under the address field, that an account exists and to sign in

#### Scenario: without JavaScript the same words come back {#accounts/FR-025/S5}
- **WHEN** a visitor's register form is posted without JavaScript and refused
- **THEN** the visitor is returned to that form, which shows the same words and
  the address they typed

#### Scenario: an unconfirmed address is sent a fresh link and waits {#accounts/FR-025/S6}
- **WHEN** an account whose address has not been confirmed signs in with its
  correct password
- **THEN** no session is started, no mail is sent by the sign-in itself, and
  the surface waits for that address, saying it must be confirmed first and
  offering a fresh link on request (`accounts/FR-083`)

## ADDED Requirements

### Requirement: `accounts/FR-083` — a person asks for a new confirmation link, within a limit

A surface waiting for an address SHALL let the person ask for a new
confirmation link. The request SHALL mail a link only to an account that
exists and is unconfirmed, and SHALL answer the same words whether or not it
did, so the answer does not reveal whether an address has an account. The
server SHALL refuse more than one request per address per minute, five per
address per hour and twenty per client per hour, mailing nothing for a
refused request.

#### Scenario: a request mails one link {#accounts/FR-083/S1}
- **GIVEN** an unconfirmed account at address A
- **WHEN** the person asks for a new link for A
- **THEN** one confirmation mail is sent to A, and the answer is the same as for an address with no account

#### Scenario: a second request inside a minute mails nothing {#accounts/FR-083/S2}
- **GIVEN** a request for A answered a moment ago
- **WHEN** another request for A arrives within the minute
- **THEN** it is refused with a wait, and no mail is sent

### Requirement: `accounts/FR-084` — a registration nobody confirmed is removed

An account whose address was never confirmed, that holds no membership and no
unexpired confirmation link, and that was registered more than seven days ago,
SHALL be removed by a scheduled job. The address SHALL then be free to
register again. Confirmed accounts and accounts with a membership SHALL never
be removed by it.

#### Scenario: an abandoned registration is removed {#accounts/FR-084/S1}
- **GIVEN** an account registered eight days ago, never confirmed, with no membership and its only link expired
- **WHEN** the job runs
- **THEN** the account is gone and its address can register again

#### Scenario: a confirmed or recent account stays {#accounts/FR-084/S2}
- **GIVEN** a confirmed account registered a year ago, and an unconfirmed one registered an hour ago
- **WHEN** the job runs
- **THEN** both accounts remain
