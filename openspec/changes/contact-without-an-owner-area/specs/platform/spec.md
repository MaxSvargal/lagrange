## ADDED Requirements

### Requirement: `platform/FR-355` - the contact item needs accounts and no owner area

The `contact` catalog item SHALL require `accounts`, and no catalog item
SHALL require `owner_area`. An application generated with `contact`
SHALL serve no `/owner` route for it and SHALL read no `ADMIN_PASSWORD`
for it. Running the `contact` generator again in an application built
with `owner_area` and the earlier `contact` SHALL move its message list
from `/owner/messages` to the inbox of `platform/FR-358` and SHALL keep
every stored message.

#### Scenario: the catalog asks for accounts {#platform/FR-355/S1}
- **WHEN** the `contact` item is read from the catalog
- **THEN** it requires `accounts` and not `owner_area`, and its summary names the form, the owner's email and the inbox behind sign-in

#### Scenario: no item requires the owner area {#platform/FR-355/S2}
- **WHEN** every item `lagrange_gen` and `lagrange_hosting` ship is read
- **THEN** none lists `owner_area` among the items it requires

#### Scenario: a new application has no owner area {#platform/FR-355/S3}
- **GIVEN** an application generated with `accounts` and `contact` and without `owner_area`
- **WHEN** its router and runtime configuration are read
- **THEN** no route starts with `/owner` and nothing reads `ADMIN_PASSWORD`

#### Scenario: regeneration moves the owner's messages {#platform/FR-355/S4}
- **GIVEN** the files of an application generated with `owner_area`, `accounts` and the earlier `contact`
- **WHEN** the `contact` generator runs in it again
- **THEN** `/owner/messages` is no longer routed nor linked from `/owner`, `/inbox` is routed, and every column the message table gains has a default, so its stored rows stay

### Requirement: `platform/FR-356` - a message is kept before anything else, and the sender is told

A message that passes the server's validation SHALL be stored before
any mail about it is attempted, and the sender SHALL be shown that it
was received. A message that fails the server's validation SHALL store
nothing, SHALL tell the sender what to fix, and SHALL show the form
again with what they typed. The form SHALL show, before it is sent, a
line saying that the name, email address and message are kept to answer
the sender, and for how long.

#### Scenario: a sent message is stored and confirmed {#platform/FR-356/S1}
- **WHEN** a visitor fills in the name, an email address and a message on `/contact` and sends it
- **THEN** one message holds those values, and the page the visitor lands on confirms it was received

#### Scenario: a refused message keeps what was typed {#platform/FR-356/S2}
- **WHEN** a visitor sends a message with the email `not an address`
- **THEN** no message is stored, the page names the email address as what to fix, and the form holds the name and message the visitor typed

#### Scenario: the form says what is kept {#platform/FR-356/S3}
- **WHEN** a visitor opens `/contact`
- **THEN** the form shows a line naming the name, email address and message, why they are kept, and "12 months"

### Requirement: `platform/FR-357` - the owner is emailed each message, and a mail failure loses nothing

For each stored message that was not filtered as spam, the application
SHALL send one email through its mailer to every account with the
`owner` or `admin` role, with `Reply-To` the sender's address, the
message's text, and the inbox's address. With no mail service
configured, or no such account, the application SHALL send nothing and
keep the message. A failed send SHALL leave the message stored and the
sender's confirmation unchanged. The inbox SHALL mark each message no
email was sent for.

#### Scenario: the owner can answer from the mail {#platform/FR-357/S1}
- **GIVEN** an application with a mail service and an account with the `owner` role
- **WHEN** a visitor sends a message from `ada@example.com`
- **THEN** one email goes to the owner's address with `Reply-To` `ada@example.com`, the message's text and the inbox's address

#### Scenario: no mail service sends nothing and keeps the message {#platform/FR-357/S2}
- **GIVEN** an application with no mail service configured and an account with the `owner` role
- **WHEN** a visitor sends a message
- **THEN** no email is sent, the message is stored, the sender sees the confirmation, and the inbox marks it as not emailed

#### Scenario: a failed send loses nothing {#platform/FR-357/S3}
- **GIVEN** an application whose mail service answers every send with an error
- **WHEN** a visitor sends a message
- **THEN** the message is stored, the sender sees the same confirmation as in S1, and the inbox marks it as not emailed

### Requirement: `platform/FR-358` - the owner reads the inbox behind the application's sign-in

The application SHALL list its stored messages, newest first, at
`/inbox`, only to a signed-in account with the `owner` or `admin`
role. A visitor who is not signed in SHALL be sent to sign in and SHALL
land on `/inbox` after signing in. A signed-in account without either
role SHALL be refused with status 403 and no message content. An
account's role SHALL be set only by a command run on the application's
server, never by a web request.

#### Scenario: the owner reads every message {#platform/FR-358/S1}
- **GIVEN** two stored messages and an account with the `owner` role
- **WHEN** the owner, signed in, opens `/inbox`
- **THEN** both messages are listed, newest first, each with the sender's name, address and text

#### Scenario: the owner signs in on the way {#platform/FR-358/S2}
- **GIVEN** an account with the `admin` role, signed out
- **WHEN** they open `/inbox` and sign in on the page it sends them to
- **THEN** they land on `/inbox` and see the messages

#### Scenario: another account is refused {#platform/FR-358/S3}
- **GIVEN** a stored message and a signed-in account with no role
- **WHEN** the account opens `/inbox`
- **THEN** the answer is 403 and holds none of the message's text

#### Scenario: a role cannot be taken from the web {#platform/FR-358/S4}
- **WHEN** a person signs up with an extra `role` field set to `owner`
- **THEN** the new account has no role, and `/inbox` refuses it with 403

#### Scenario: the server grants the role {#platform/FR-358/S5}
- **GIVEN** an account with no role
- **WHEN** the grant command runs on the server with that account's email and `owner`
- **THEN** the account opens `/inbox`

### Requirement: `platform/FR-359` - spam is stopped without a CAPTCHA

The contact form SHALL carry a field hidden from people. A message with
that field filled SHALL get the same answer as any other, SHALL be
kept marked as filtered, SHALL NOT be emailed, and SHALL be listed in
the inbox apart from the other messages. More than 5 messages from one
client address within 10 minutes SHALL be refused with how long to
wait, storing nothing and keeping what the sender typed. The form SHALL
load no CAPTCHA and no script from another site.

#### Scenario: the hidden field filters a message {#platform/FR-359/S1}
- **GIVEN** an application with a mail service and an account with the `owner` role
- **WHEN** a client posts a message with the hidden field filled
- **THEN** the answer is the confirmation of `platform/FR-356/S1`, no email is sent, and the inbox lists the message under filtered messages only

#### Scenario: a flood from one address is slowed {#platform/FR-359/S2}
- **GIVEN** 5 messages sent from one client address in the last 10 minutes
- **WHEN** a sixth is sent from that address
- **THEN** it is not stored, the page says how long to wait, and the form holds what was typed

#### Scenario: another address is not slowed {#platform/FR-359/S3}
- **GIVEN** the address of S2 at its limit
- **WHEN** a message is sent from another client address
- **THEN** it is stored and confirmed

### Requirement: `platform/FR-360` - messages are deleted after the retention period

The application SHALL delete, at least once a day, every stored message
older than its retention period: 12 months unless the application
configures another. The line of `platform/FR-356` SHALL state the
configured period.

#### Scenario: an old message is deleted, a recent one kept {#platform/FR-360/S1}
- **GIVEN** a message stored 12 months and 1 day ago and one stored 11 months ago
- **WHEN** the daily deletion runs
- **THEN** the first is gone and the second is listed in the inbox

#### Scenario: a configured period is used and stated {#platform/FR-360/S2}
- **GIVEN** an application configured to keep messages 6 months, with a message stored 7 months ago
- **WHEN** the daily deletion runs and a visitor opens `/contact`
- **THEN** the message is gone, and the form's line says "6 months"
