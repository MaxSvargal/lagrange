## ADDED Requirements

### Requirement: `accounts/FR-097` - every visitor sign-in provider refuses a replayed, expired or altered answer

A provider of `visitor_sign_in` SHALL turn a provider's answer into an
identity only once, only within its time, and only when it is unaltered,
and SHALL pass the package's provider contract suite.

#### Scenario: an answer used twice {#accounts/FR-097/S1}
- **WHEN** any provider's valid answer is finished twice
- **THEN** the first gives an identity and the second is refused as replayed

#### Scenario: an altered answer {#accounts/FR-097/S2}
- **WHEN** any field of a provider's valid answer is changed
- **THEN** it is refused as invalid and no identity is made

### Requirement: `accounts/FR-098` - a mail link signs a visitor in once, by its button, within 15 minutes

Asking for a mail link SHALL send a single-use link valid for 15 minutes
that opens a confirmation page and signs in only on its button. At most 3
links SHALL be sent per address per 15 minutes, and every request SHALL
be answered alike whether or not the address has an account.

#### Scenario: a mail scanner spends nothing {#accounts/FR-098/S1}
- **WHEN** a link is fetched by a scanner and then the visitor presses its button
- **THEN** the fetch shows the page only and the button signs the visitor in

#### Scenario: a fourth request in 15 minutes {#accounts/FR-098/S2}
- **WHEN** four links are asked for one address in 15 minutes
- **THEN** three mails are sent and all four requests are answered as sent

### Requirement: `accounts/FR-099` - Google sign-in checks its state, nonce and token

Sign-in with Google SHALL use the code flow with PKCE, a state and a
nonce bound to the visitor's browser, and SHALL accept an `id_token` only
when its signature matches Google's published keys and its issuer,
audience, expiry and nonce match. Its credentials SHALL come from a
`:sign_in` connection.

#### Scenario: a token for another client {#accounts/FR-099/S1}
- **WHEN** Google's answer carries an `id_token` whose audience is another client id
- **THEN** sign-in is refused and the refusal is logged without the token

#### Scenario: a state from another browser {#accounts/FR-099/S2}
- **WHEN** a callback arrives with a state that was not issued to this browser
- **THEN** sign-in is refused

### Requirement: `accounts/FR-100` - Telegram sign-in checks the widget's hash and age

Sign-in with Telegram SHALL accept the login widget's fields only when
their hash matches the bot's token from a `:sign_in` connection and
`auth_date` is within 24 hours, and the identity SHALL carry no email.

#### Scenario: a stale or forged login {#accounts/FR-100/S1}
- **WHEN** a widget answer is 25 hours old, or its hash is made with another bot's token
- **THEN** sign-in is refused

### Requirement: `accounts/FR-101` - an identity joins an account only by a verified, equal email

A new identity SHALL join an existing account only when its email is
verified by its provider and equal to a verified email of that account;
otherwise it SHALL start a new account, which a signed-in visitor may link
from the account page.

#### Scenario: an unverified email does not take an account {#accounts/FR-101/S1}
- **WHEN** an identity with an unverified email equal to an account's email signs in
- **THEN** a new account is made and the existing account is unchanged

#### Scenario: a verified email joins {#accounts/FR-101/S2}
- **WHEN** a Google identity with a verified email equal to an account's verified email signs in
- **THEN** it joins that account

### Requirement: `accounts/FR-102` - a visitor's session belongs to one host and ends everywhere at once

A visitor session SHALL be a cookie bound to one host, signed with a key
derived from that host's secret, sliding 60 days from the last visit, and
ending a visitor's sessions SHALL sign them out on every device on their
next request. The platform's own sign-in SHALL offer Telegram through the
same provider.

#### Scenario: a cookie on another host {#accounts/FR-102/S1}
- **WHEN** a session cookie of `a.example` is sent to `b.example` on the same platform
- **THEN** the visitor is signed out on `b.example`

#### Scenario: ending all sessions {#accounts/FR-102/S2}
- **WHEN** a visitor signed in on two devices has their sessions ended
- **THEN** each device's next request is signed out

#### Scenario: Telegram on the platform's sign-in {#accounts/FR-102/S3}
- **WHEN** the platform has an active `:sign_in` Telegram connection and a person signs in with a valid widget answer
- **THEN** they are signed in to their account through the same provider check as a visitor
