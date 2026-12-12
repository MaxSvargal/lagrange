## ADDED Requirements

### Requirement: `accounts/FR-078` - an existing account gains a membership, and a current member is not invited again

Accepting an invitation with an account that already holds the invited address SHALL grant a membership to that account and SHALL create no second account. Inviting an address that already belongs to a member of the organization SHALL be refused as already a member, and no invitation SHALL be written or mailed.

#### Scenario: an address with an account accepts {#accounts/FR-078/S1}
- **GIVEN** an account holding x@example.com and a pending invitation from organization O to that address
- **WHEN** the account accepts the invitation
- **THEN** the account is a member of O and there is still exactly one account for x@example.com

#### Scenario: a current member is invited {#accounts/FR-078/S2}
- **GIVEN** member M of organization O holding x@example.com
- **WHEN** an owner of O invites x@example.com
- **THEN** the invitation is refused as already a member, no invitation is written and no mail is queued

### Requirement: `accounts/FR-079` - a reset request mails only an existing account and answers alike

A password-reset request SHALL be answered the same way whether or not the address has an account, and SHALL queue a reset mail only for an address that has one, in that account's language. A blank address SHALL be answered the same way and SHALL look nothing up.

#### Scenario: an unknown address {#accounts/FR-079/S1}
- **GIVEN** no account holds nobody@example.com
- **WHEN** a reset is requested for nobody@example.com
- **THEN** the answer is the one a registered address gets, and no mail is queued

#### Scenario: a registered address {#accounts/FR-079/S2}
- **GIVEN** an account holding x@example.com whose chosen language L is not the platform default
- **WHEN** a reset is requested for x@example.com
- **THEN** one reset mail is queued to x@example.com in L

### Requirement: `accounts/FR-080` - a reset link works once and expires

A password-reset link SHALL set a password at most once, and SHALL NOT set one after three days from when it was issued.

#### Scenario: a used link {#accounts/FR-080/S1}
- **GIVEN** a reset link that has set a new password
- **WHEN** the same link is used again with another password
- **THEN** the reset is refused and the first new password still signs in

#### Scenario: an expired link {#accounts/FR-080/S2}
- **GIVEN** a reset link issued more than three days ago and never used
- **WHEN** it is used to set a password
- **THEN** the reset is refused and the earlier password still signs in

### Requirement: `accounts/FR-081` - invitation mail escapes names

The invitation mail SHALL show the inviter's name and the organization's name as text: markup in either SHALL be escaped in the HTML body and SHALL NOT be interpreted.

#### Scenario: an organization named with markup {#accounts/FR-081/S1}
- **GIVEN** organization `<b>Acme</b>` and an inviter named `<img src=x>`
- **WHEN** an invitation from that inviter is mailed
- **THEN** the HTML body contains `&lt;b&gt;Acme&lt;/b&gt;` and `&lt;img src=x&gt;`, and neither tag

### Requirement: `accounts/FR-082` - a product declares the per-address sign-in limit

A product SHALL be able to declare, in its `sign_in` declaration, how many sign-in attempts an address takes within a number of minutes from one hour or less. The declared limit SHALL replace the platform's per-address sign-in limit of `accounts/FR-049`; the other limits, the remembered browser's exemption and the hour's ceiling SHALL apply as before. A declaration of more than sixty minutes SHALL be refused when the product compiles. A product that declares no limit SHALL keep the platform's.

#### Scenario: five in fifteen minutes {#accounts/FR-082/S1}
- **GIVEN** a product that declares 5 attempts in 15 minutes per address
- **WHEN** six different clients each try to sign in to x@example.com once within 15 minutes
- **THEN** the sixth is refused with a wait of at most 15 minutes, without being tried

#### Scenario: the owner's browser {#accounts/FR-082/S2}
- **GIVEN** the same product, and the per-address limit of x@example.com used up by other clients
- **WHEN** a browser that signed in to x@example.com before tries again
- **THEN** its sign-in is tried

#### Scenario: no declaration {#accounts/FR-082/S3}
- **GIVEN** a product that declares no per-address limit
- **WHEN** fifty-one different clients each try to sign in to x@example.com once within an hour
- **THEN** the fiftieth is tried and the fifty-first is refused, as `accounts/FR-049` says
