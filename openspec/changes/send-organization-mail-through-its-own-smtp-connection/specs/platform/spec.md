## ADDED Requirements

### Requirement: `platform/FR-306` - an organization connects its own mail server, checked before use

An owner SHALL connect an organization's own mail server by its address,
port, TLS mode, user name, password and sender. Activating the connection
SHALL log in to the server without sending mail, and SHALL leave the
connection a draft with the server's answer when the login fails. A server
whose address resolves to a private, loopback or link-local address SHALL
be refused before any connection is made.

#### Scenario: a wrong password stays a draft {#platform/FR-306/S1}
- **GIVEN** a test SMTP server with TLS that refuses the login with `535 5.7.8 Authentication failed`
- **WHEN** an owner activates a connection to it with a wrong password
- **THEN** the connection stays a draft, shows the server's answer, and the server received no message

#### Scenario: a private address is refused {#platform/FR-306/S2}
- **WHEN** an owner activates a connection whose server name resolves to `10.0.0.5`
- **THEN** the connection stays a draft with "address not allowed", and no connection to that address was made

### Requirement: `platform/FR-307` - an organization's mail leaves through its own server, over verified TLS, from its own address

A mail sent through an organization's connection SHALL go to its server
over TLS that verifies the server's certificate and name, SHALL carry the
connection's sender address and name, and SHALL carry a message id built
from the message's stable reference, so a resend after a lost reply is the
same mail to a mail program.

#### Scenario: delivered from the organization's address {#platform/FR-307/S1}
- **GIVEN** an active connection to a test SMTP server with a certificate from the test authority and sender `Studio <office@studio.test>`
- **WHEN** a mail is delivered through it
- **THEN** the server received it over TLS with `From: Studio <office@studio.test>`, and its `Message-ID` is built from the message's reference

#### Scenario: a certificate for another name is refused {#platform/FR-307/S2}
- **GIVEN** a test server whose certificate names `other.test`
- **WHEN** a mail is delivered through a connection to `smtp.studio.test`
- **THEN** no mail is sent, and the delivery fails as transient with a certificate error

### Requirement: `platform/FR-308` - the server's answer decides what happens to the mail

The provider SHALL answer a mail the server accepted with its reply as the
receipt; a refusal for a wrong or missing login as one that needs a person;
any other permanent refusal as permanent for that mail; a temporary
refusal, a dropped connection or a timeout as transient.

#### Scenario: four answers {#platform/FR-308/S1}
- **WHEN** the test server answers `250 2.0.0 queued as 7F3`, `535 5.7.8`, `550 5.1.1 no such user` and `451 4.3.0 try later` to four mails
- **THEN** the provider answers accepted with receipt `queued as 7F3`, a failure needing a person, a permanent failure, and a transient failure, in that order

### Requirement: `platform/FR-309` - notifications use the organization's mail when it has one, and sign-in mail never does

A notification by email for a person of an organization SHALL be sent
through the organization's default active mail connection when one exists,
and through the platform's mailer otherwise or when that delivery fails.
Mail about signing in or the account itself SHALL always be sent through
the platform's mailer.

#### Scenario: no connection, platform mailer {#platform/FR-309/S1}
- **GIVEN** an organization with no mail connection and a product declaring the kernel mail channel adapter
- **WHEN** a notification by email is sent to one of its members
- **THEN** the platform mailer sent it from the platform's address

#### Scenario: a paused connection falls back once {#platform/FR-309/S2}
- **GIVEN** an organization whose default mail connection is paused
- **WHEN** a notification by email is sent to one of its members
- **THEN** the platform mailer sent it once, and the organization's server received nothing

#### Scenario: sign-in mail stays on the platform {#platform/FR-309/S3}
- **GIVEN** an organization with an active default mail connection
- **WHEN** one of its members asks for a sign-in link
- **THEN** the platform mailer sent the link, and the organization's server received nothing

### Requirement: `platform/FR-310` - each mail exchange is logged without its secrets

Every exchange with an organization's mail server SHALL be recorded in the
exchange log with the server, port, TLS mode, sender, number of
recipients, size and the server's reply, and SHALL NOT contain the
password, in clear or in any encoding the login used.

#### Scenario: a logged login carries no password {#platform/FR-310/S1}
- **GIVEN** a connection whose password is `Pa55-word!`
- **WHEN** a mail is delivered and the exchange log entry is read
- **THEN** the entry names the server, port 465, `ssl`, the sender, 1 recipient, the size and `250 2.0.0 queued as 7F3`, and neither the password nor its base64 form, alone or as `\0user\0password`, appears in the entry or the application log
