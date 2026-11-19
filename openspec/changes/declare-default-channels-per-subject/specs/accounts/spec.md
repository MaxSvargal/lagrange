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

## MODIFIED Requirements

### Requirement: `accounts/FR-011` - a person decides for themselves what they are told about, and until they do the product's declared default answers

A member of an organization SHALL be able to record, for each subject the
platform can notify about, whether they want to be told. The record belongs to
the person who holds it: nobody SHALL read another person's records and nobody
SHALL write them, including another member of the same organization and
including the member who granted them their membership.

**Absence means the product's declared default, and silence without one.** A
person who holds no record for a subject SHALL be told on exactly the channels
the product's declaration names as that subject's default (`platform/FR-035`,
`accounts/FR-092`), and on no other; when the declaration names none, absence
MUST mean silence. The notifying paths MUST NOT fall back to a platform-wide
default, an organization default, or the preference of whoever created the
project, and MUST NOT write a record on the person's behalf: a declared default
is read, never stored as the person's answer. A platform that writes such a row
has taken a decision nobody took, and the person it told has no control to
point at when they ask why.

The subjects a person may express a preference about MUST be exactly those the
platform holds an event for. A subject with no event behind it is a switch that
cannot fire, and offering one is worse than the marked control it would replace:
a marked control says it is not connected.

A preference MUST be one record per person, per organization, per subject, per
project - and MUST remain one when the subject is not about a project and no
project is named. This is called out because the obvious declaration does not
hold it: a uniqueness rule over a nullable column admits unlimited rows whose
null makes each pair distinct, so a person could accumulate one duplicate record
per act of setting exactly the subject that has no project.

A preference MUST NOT carry a foreign key to the project it names.
`Axonn.Hosting.Project` records why an owner is referenced by value rather than
by key, and the same reasoning governs here in the other direction: the
reference is a value this domain stores, not an edge this domain takes on.

#### Scenario: nothing asked for, nothing sent {#accounts/FR-011/S1}
- **WHEN** an event occurs for a subject the product declares no default for, and a person holds no record for it
- **THEN** that person is told nothing on any channel
- **AND** this holds for every such subject, asserted over the whole set rather than one member of it

#### Scenario: a preference is the holder's own {#accounts/FR-011/S2}
- **WHEN** a member of an organization reads or writes notification preferences
- **THEN** only their own records are returned and only their own are changed
- **AND** a second member of the same organization can neither read nor change
  them

#### Scenario: a subject the platform cannot notify about {#accounts/FR-011/S3}
- **WHEN** a preference is set for a subject outside the set the platform holds
  an event for
- **THEN** it is refused, naming the subject
- **AND** it is not accepted and silently ignored, which would leave a person
  believing they had asked to be told

#### Scenario: setting the same preference twice {#accounts/FR-011/S4}
- **WHEN** a person sets the same preference a second time
- **THEN** they hold one record for it, not two
- **AND** this holds for a subject that names no project as well as for one that
  does

## RENAMED Requirements

- FROM: `### Requirement: `accounts/FR-011` — a person decides for themselves what they are told about, and silence is the answer until they do`
- TO: `### Requirement: `accounts/FR-011` - a person decides for themselves what they are told about, and until they do the product's declared default answers`
