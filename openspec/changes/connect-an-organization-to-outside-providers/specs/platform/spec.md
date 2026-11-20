## ADDED Requirements

### Requirement: `platform/FR-289` - an organization connects only the providers the product declares, and stubs never in production

An organization SHALL be able to create a connection only to a provider the
product declares, for the direction that provider is declared for. A
provider the product marks as a stub SHALL be offered and usable in
development and test, and SHALL be neither offered nor usable in a
production release, where an existing connection to it SHALL refuse to
deliver.

#### Scenario: an undeclared provider is refused {#platform/FR-289/S1}
- **WHEN** an owner creates a connection to provider `:nowhere`, which the product does not declare
- **THEN** the creation is refused, naming the provider

#### Scenario: a stub is hidden in production {#platform/FR-289/S2}
- **GIVEN** a product that declares stub provider `:fake_sms`
- **WHEN** the providers offered for `:sms` are listed in a production release, and a connection to `:fake_sms` is asked to deliver there
- **THEN** `:fake_sms` is not listed and the delivery is refused as permanent

### Requirement: `platform/FR-290` - a connection is used only after its provider's check passes

A new connection SHALL be a draft and SHALL NOT deliver. Activating it, or
resuming a paused one, SHALL first run the provider's check with the stored
settings and credentials, and SHALL leave the connection as it was, with the
check's reason, when the check fails. Changing a connection's credentials or
settings SHALL return an active connection to draft until it is checked
again.

#### Scenario: a failing check keeps it a draft {#platform/FR-290/S1}
- **GIVEN** a draft connection whose stub provider's check answers "login refused"
- **WHEN** an owner activates it
- **THEN** it stays a draft, the answer names "login refused", and a delivery through it is refused

#### Scenario: new credentials need a new check {#platform/FR-290/S2}
- **GIVEN** an active connection
- **WHEN** an owner changes its credentials
- **THEN** it is a draft until activated again with a passing check

### Requirement: `platform/FR-291` - an organization has at most one default connection per direction

An organization SHALL have at most one default active connection per
direction. Making a connection the default SHALL make the previous default
of that direction no longer the default, in the same transaction. A
delivery that names no connection SHALL go through the default of its
direction, and SHALL be refused with "no connection" when there is none.

#### Scenario: a new default replaces the old {#platform/FR-291/S1}
- **GIVEN** active SMS connections A (default) and B in organization O
- **WHEN** an owner makes B the default
- **THEN** B is the only default for `:sms` in O, and the next SMS delivery goes through B

#### Scenario: no default, no delivery {#platform/FR-291/S2}
- **WHEN** a delivery for `:sms` is asked in an organization with no active SMS connection
- **THEN** it is refused as "no connection", and nothing is sent

### Requirement: `platform/FR-292` - a connection belongs to one organization and never shows its credentials

A connection SHALL be read, changed and used only within its organization,
by the members the product's authority allows. Its credentials SHALL be
stored as declared secrets (`platform/FR-279`) and SHALL be readable by no
member, including the one who entered them; its other settings SHALL be
readable. A provider SHALL receive the credentials only through its call
context, and every call it makes through that context SHALL be logged
with them masked (`platform/FR-285`).

#### Scenario: another organization cannot use it {#platform/FR-292/S1}
- **WHEN** a delivery in organization P names connection C of organization O
- **THEN** it is refused as if C did not exist

#### Scenario: the creator reads settings, not credentials {#platform/FR-292/S2}
- **GIVEN** an owner who created a connection with login "acme" and password "s3cret-pw"
- **WHEN** they read the connection
- **THEN** they see "acme" and no "s3cret-pw"

#### Scenario: the provider's call is logged masked {#platform/FR-292/S3}
- **WHEN** a stub provider delivers through its context, sending the password in a form body
- **THEN** one exchange entry exists for the connection and holds no "s3cret-pw"

### Requirement: `platform/FR-293` - a connection that keeps failing pauses and tells the organization

A connection SHALL count deliveries that fail in a row, and a successful
delivery SHALL reset the count. A failure the provider marks as needing a
person (refused credentials) SHALL pause the connection at once; otherwise
the connection SHALL pause when the count reaches the configured limit. A
pause SHALL record its reason, SHALL stop deliveries through the
connection, and SHALL notify the organization's members of the platform
subject `integration_failing` once per pause.

#### Scenario: the limit pauses and notifies once {#platform/FR-293/S1}
- **GIVEN** a limit of 3 and an active connection whose stub fails each delivery as retryable
- **WHEN** four deliveries are asked
- **THEN** the third pauses the connection, the fourth is refused as paused, and subscribed members are notified once

#### Scenario: refused credentials pause at once {#platform/FR-293/S2}
- **WHEN** the stub fails a delivery marked as needing a person
- **THEN** the connection pauses after that one failure, with the provider's reason

#### Scenario: a success resets the count {#platform/FR-293/S3}
- **GIVEN** two failures in a row, limit 3
- **WHEN** the next delivery succeeds and two more fail
- **THEN** the connection stays active

### Requirement: `platform/FR-294` - an SMS's length is counted in the parts the network bills

The platform SHALL count the parts an SMS text takes: up to 160 characters
in one part and 153 per part beyond, when every character is in the GSM
03.38 alphabet, its extension characters counting two; otherwise up to 70
in one part and 67 per part beyond, counting UTF-16 code units.

#### Scenario: GSM and UCS-2 boundaries {#platform/FR-294/S1}
- **WHEN** the parts are counted for 160 and 161 GSM characters, 80 GSM characters with one `€`, and 70 and 71 Cyrillic characters
- **THEN** the counts are 1, 2, 1, 1 and 2

### Requirement: `platform/FR-295` - a product adds a provider by declaration and one adapter

A product SHALL offer a provider to its organizations by declaring it, with
its direction, in its product declaration and by writing one adapter that
implements the check and the delivery over the platform's call context. The
product SHALL write no connection storage, state handling, default choice,
credential encryption, call logging, pausing or notification code. A
declared adapter that does not implement the provider behaviour SHALL fail
the compile naming the provider.

#### Scenario: a fixture product delivers through a declared provider {#platform/FR-295/S1}
- **GIVEN** a fixture product that declares provider `:pager_gw` for a product direction `:pager` with an adapter implementing only check and deliver
- **WHEN** an owner creates, activates and makes default a connection, and the product asks to deliver a `:pager` message
- **THEN** the adapter's deliver receives the revealed credentials and the settings, one masked exchange entry is written, and the delivery's receipt is returned

#### Scenario: a module that is not a provider fails the compile {#platform/FR-295/S2}
- **WHEN** a fixture product declares a provider whose adapter lacks `deliver/2`
- **THEN** compiling the product fails, naming the provider and the missing callback
