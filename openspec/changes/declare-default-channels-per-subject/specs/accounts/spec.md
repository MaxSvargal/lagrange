## ADDED Requirements

### Requirement: `accounts/FR-092` - a subject's default names the channels it is on before a person answers

A product SHALL be able to declare, for each subject, the channels it is on
for a person who has not answered for that subject on that channel. A person
without an answer for a channel SHALL be notified on it when the subject's
default names it, and SHALL NOT be when it does not. An answer for a channel,
on or off, SHALL decide that channel whatever the default. The default SHALL
apply to a member who joined and to a subject declared after the release that
introduced it, with no record written on the person's behalf. A default of
"on" with no channel named SHALL mean email, as before this change.

#### Scenario: two channels by default {#accounts/FR-092/S1}
- **GIVEN** subject `shift_due` declared on by default on a declared fixture channel `:pager` and on email, and a member with no answer for it
- **WHEN** a `shift_due` notification is sent in the member's organization
- **THEN** the member gets it on `:pager` and by email, and no preference record exists for them

#### Scenario: an answer overrides the default for its channel only {#accounts/FR-092/S2}
- **GIVEN** the subject of S1 and a member who turned it off on email
- **WHEN** a `shift_due` notification is sent
- **THEN** the member gets it on `:pager` and not by email

#### Scenario: a member who joins later gets the default {#accounts/FR-092/S3}
- **GIVEN** the subject of S1
- **WHEN** a person joins the organization and a `shift_due` notification is sent
- **THEN** the new member gets it on `:pager` and by email

#### Scenario: an older boolean default is unchanged {#accounts/FR-092/S4}
- **WHEN** the platform's `payment_due` notification is sent to a member with no answer
- **THEN** it goes by email only, as before this change

### Requirement: `accounts/FR-093` - a channel the organization cannot use goes to email

A channel adapter MAY answer whether it can deliver for one organization.
When it answers no, a notification for that organization that would go on
that channel, by a person's answer or by default, SHALL go by email once
instead, as an unlinked messenger channel does (`accounts/FR-043`), and
SHALL NOT be lost. A channel whose adapter gives no answer SHALL count as
usable in every organization.

#### Scenario: no provider connected, email instead {#accounts/FR-093/S1}
- **GIVEN** a declared `:sms` channel whose adapter answers no for organization O, and a member of O who enabled `shift_due` on SMS only
- **WHEN** a `shift_due` notification is sent in O
- **THEN** the member gets it by email once and nothing is sent on SMS

#### Scenario: another organization still gets SMS {#accounts/FR-093/S2}
- **GIVEN** the same member also in organization P, where the adapter answers yes
- **WHEN** a `shift_due` notification is sent in P
- **THEN** the member gets it on SMS and not by email

### Requirement: `accounts/FR-094` - a product sets channel defaults by declaration alone

A product SHALL set a subject's default channels in its product declaration,
next to the subject, and SHALL write no preference record, migration or
sign-up code for it. A declaration that names a channel the release does not
declare SHALL fail at compile time, naming the subject and the channel.

#### Scenario: an undeclared default channel fails the compile {#accounts/FR-094/S1}
- **WHEN** a fixture product declares `default: [:fax]` for a subject and declares no `:fax` channel
- **THEN** compiling the product fails with a message naming the subject and `:fax`

#### Scenario: a declaration alone sets the default {#accounts/FR-094/S2}
- **GIVEN** a fixture product that declares channel `:pager` and `default: [:pager]` for subject `report_ready`, and no other code for it
- **WHEN** a `report_ready` notification is sent to a member with no answer
- **THEN** the member gets it on `:pager` and no mail
