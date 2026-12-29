# accounts Specification

## Purpose
Who a person is, which organizations they belong to, and how they come to
belong — identity, membership, invitation, and the append-only record of what
happened to an account. The structure lives in `Axonn.Accounts` and is derived
by `mix openspec.ash.sync`.

## Requirements

### Requirement: `accounts/FR-001` — a member sees their organization's members, and admitting them to that does not admit them to anything else

A member of an organization SHALL be able to read the grants referencing that
organization. Someone who is not a member SHALL learn nothing from the same
request — not the organization's size, not whether it exists, and not whether
any particular person belongs to it.

Admitting members to this question MUST NOT admit anyone to any other read of
the same records. Every read that is authorized today MUST remain authorized to
exactly the actors it is authorized to today.

Evidence: [2026-09-10-organization-settings](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-10-organization-settings/specs/accounts/spec.md).

Every member of an organization is admitted equally. There is no role, and this
requirement MUST NOT be read as establishing one.

#### Scenario: a member reads the roster {#accounts/FR-001/S1}
- **WHEN** a member of an organization asks for that organization's members
- **THEN** every grant referencing the organization is returned

#### Scenario: the widening reaches one question only {#accounts/FR-001/S2}
- **WHEN** someone who is not a member of the organization asks the same
  question, or asks it with no actor at all
- **THEN** they learn nothing about the organization
- **AND** every other read of these records admits exactly the actors it
  admitted before this change, which MUST be asserted rather than assumed

### Requirement: `accounts/FR-002` — a membership is ended by a member of the same organization, and the ending is recorded

A member of an organization SHALL be able to withdraw a grant referencing that
organization. Anyone who is not a member of *that* organization SHALL be
refused, including a member of a different one.

The withdrawal MUST leave a durable record of who withdrew it, from which
organization, and when — including when the withdrawal removes the last trace of
the grant itself. `017/FR-017` is the standing requirement.

The organization a withdrawal concerns MUST NOT be recovered from the withdrawn
row. A hard destroy carries no attributes and no parameters, so anything read
back from the row is read back from a row that no longer exists.

#### Scenario: a member withdraws another member's grant {#accounts/FR-002/S1}
- **WHEN** a member of an organization withdraws a grant referencing it
- **THEN** the grant is gone
- **AND** an audit record identifies who withdrew it, which organization it
  concerned, and when

#### Scenario: a member of another organization is refused {#accounts/FR-002/S2}
- **WHEN** a member of a different organization attempts the same withdrawal
- **THEN** it is refused and the grant remains

### Requirement: `accounts/FR-003` — the acts recorded against one organization are readable by its members, one organization at a time

A member of an organization SHALL be able to read the identity acts recorded
against that organization — memberships granted and withdrawn, invitations
issued and accepted — most recent first. The read SHALL return the acts of that
organization and of no other.

The organization an act concerns is not a column on the log; it is written into
the recorded event's metadata when the act happens, because a hard destroy
carries nothing else that could identify it. A read scoped by anything derived
from the subject row is therefore wrong for exactly the acts that matter most,
and MUST NOT be used.

An act whose subject has since been destroyed MUST still be returned. That is
the whole reason the log exists rather than a version table.

#### Scenario: a member reads the organization's acts {#accounts/FR-003/S1}
- **WHEN** a member asks for their organization's recorded acts
- **THEN** the acts are returned most recent first

#### Scenario: one organization's acts, including ended ones {#accounts/FR-003/S2}
- **WHEN** acts have been recorded against two organizations, and one of the
  subjects in each has since been withdrawn
- **THEN** the read returns every act of the asked-for organization, the
  withdrawals included
- **AND** returns nothing recorded against the other organization

### Requirement: `accounts/FR-004` — an invitation an organization issued is visible to that organization

A member SHALL be able to see the invitations outstanding for their
organization, whoever issued them, so that two members do not invite the same
person twice and an unanswered invitation is visible to someone who can act on
it.

An invitation's existence MUST NOT be disclosed to anyone outside the
organization it was issued for.

#### Scenario: a member sees an invitation another member issued {#accounts/FR-004/S1}
- **WHEN** one member issues an invitation and a second member of the same
  organization asks what is outstanding
- **THEN** the invitation is listed

#### Scenario: outside the organization, nothing {#accounts/FR-004/S2}
- **WHEN** someone who is not a member of the organization asks the same
  question
- **THEN** nothing is returned, and the invited address is not disclosed

### Requirement: `accounts/FR-005` — a member may put a name to the other members, and to nothing else

A member of an organization SHALL be able to read the accounts behind the grants
referencing that organization. Someone who is not a member of that organization
SHALL learn nothing from the same request.

Evidence: [2026-09-10-organization-settings](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-10-organization-settings/specs/accounts/spec.md).

`Lagrange.Accounts.User` is the resource authentication itself reads. Admitting
members to this question MUST NOT admit anyone to any other read of it — not to
the subject lookup performed on every request, not to the email lookup, and not
to sign-in. This is asserted directly rather than argued, because a widening
here is a widening of the account store.

Nothing beyond what identifies a person on a roster is disclosed by satisfying
this requirement. Credentials, tokens and confirmation state are not part of the
answer and MUST NOT become part of it.

#### Scenario: a member names the other members {#accounts/FR-005/S1}
- **WHEN** a member of an organization asks for the accounts belonging to that
  organization
- **THEN** every member of it is returned, identified
- **AND** someone who is not a member of it, and a request with no actor at all,
  are told nothing — neither the members nor whether the organization exists

#### Scenario: authentication is widened by nothing {#accounts/FR-005/S2}
- **WHEN** the reads authentication depends on are performed after this change
- **THEN** each admits exactly the actors it admitted before it, which MUST be
  asserted against the actual actions rather than assumed from the placement of
  a policy

### Requirement: `accounts/FR-015` — the front door renders the product for a visitor, and still resolves from session state alone

The product's root address MUST answer a request with no session by rendering
the product's opening screen, and MUST NOT refuse it, redirect it to an
identity screen, or answer it with a page about the product.

For a session that carries a user, the address MUST resolve from session state
alone: the organization the session is bound to, the brief it holds, and
nothing else. It MUST NOT read a referer, a return path, a "last visited" key
or any query parameter, and it MUST NOT depend on which surface the session
arrived from.

A signed-in session that holds no brief MUST reach the destination it reaches
today: the organization surface when the session is bound to none, the
workspace when it is bound to one.

Evidence: [2026-09-15-let-a-visitor-type-before-signing-in](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-15-let-a-visitor-type-before-signing-in/specs/accounts/spec.md).

#### Scenario: a visitor is served, not redirected {#accounts/FR-015/S1}
- **WHEN** a request with no session reaches the root address, with or without
  query parameters
- **THEN** the opening screen is rendered at that address, no redirect is
  issued, and no query parameter changes what is rendered

#### Scenario: a signed-in session holding no brief goes where it went before {#accounts/FR-015/S2}
- **WHEN** a signed-in session that holds no brief reaches the root address
- **THEN** a session bound to no organization reaches the organization
  surface, and a session bound to one reaches the workspace

### Requirement: `accounts/FR-016` — an arrival holding a brief is given an organization rather than asked for one

When a session arrives signed-in and the account has no membership, the
platform MUST create an organization named **Default** for that account, grant
the membership, and bind the session to it. This is the same act the
organizations surface performs when a person fills in its creation form. The
platform MUST then carry the session on to the workspace. This holds whether or
not the session holds a brief.

The organization is created rather than asked for because a form asking what
to call an organization is a question nobody can answer before the first
project exists. The name is changed later in the
organization's settings (`studio/FR-026`).

An account that **has** memberships MUST resolve exactly as it does today.
One membership binds without being asked; several present the choice. Nothing
here creates a second organization for somebody who already has one, and
nothing here binds a session to an organization the account is not a member
of.

A creation that is refused MUST be answered as a refusal. It MUST NOT fall
back to binding some other organization, and a held brief MUST NOT be lost by
it (`studio/FR-207`).

A repeated arrival MUST NOT found a second organization. Creation is
idempotent for the same account and name (`tenancy/FR-013`), so a second
arrival before the first binding sticks enters the organization the first one
founded.

#### Scenario: an arrival with a brief and no membership {#accounts/FR-016/S1}
- **WHEN** a session holding a brief arrives signed-in for an account with no
  membership
- **THEN** an organization named Default is created for that account, the
  account is a member of it, the session is bound to it, and the session
  reaches the workspace

#### Scenario: an arrival with a brief and existing memberships {#accounts/FR-016/S2}
- **WHEN** a session holding a brief arrives signed-in for an account that
  already has one or more memberships
- **THEN** no organization is created, and the session is bound by the same
  resolution that binds a session holding no brief

#### Scenario: an arrival with no brief and no membership {#accounts/FR-016/S3}
- **WHEN** a session holding no brief arrives signed-in for an account with no
  membership
- **THEN** an organization named Default is created, the session is bound to
  it, and the session reaches the workspace without being shown the
  organization-creation form

#### Scenario: an account with a domain-join offer is asked {#accounts/FR-016/S4}
- **WHEN** a session arrives signed-in for an account with no membership whose
  email domain is the domain of another organization's members
- **THEN** an organization named Default is created and the session is bound
  to it
- **AND** no offer to join the other organization is shown

#### Scenario: two arrivals found one organization {#accounts/FR-016/S5}
- **WHEN** two requests from the same account with no membership arrive
  concurrently
- **THEN** exactly one organization is created for that account, and both
  sessions are bound to it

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

### Requirement: `accounts/FR-012` — an invitation that is accepted tells the members who asked to be told

When an invitation is accepted and the membership it grants comes into
existence, every member of that organization holding an enabled preference for
the subject SHALL be mailed, and nobody else SHALL be. The person who just
joined is not mailed about their own arrival.

The mail MUST be sent once per accepted invitation. Acceptance is already
single-use, and this requirement takes that guarantee rather than adding one of
its own: a second acceptance attempt on the same invitation is refused, and a
refused acceptance MUST send nothing.

Sending MUST NOT be able to undo the membership. If the mail cannot be enqueued
the grant still stands, because a person who cannot be told about a membership
is a smaller failure than a person who was told they had joined and had not.
The converse is also required: a membership that does not commit MUST NOT
produce a mail.

Every notification mail MUST name the preference that produced it and MUST lead
to the surface holding that preference. A mail a person cannot trace back to a
control they set is a mail they can only stop by leaving the organization.

#### Scenario: the members who asked are told {#accounts/FR-012/S1}
- **WHEN** an invitation is accepted
- **THEN** each member of that organization holding an enabled preference for
  the subject is mailed
- **AND** members holding no preference, members holding a disabled one, and
  members of other organizations are mailed nothing

#### Scenario: a refused second acceptance {#accounts/FR-012/S2}
- **WHEN** the same invitation is accepted a second time and refused
- **THEN** no second mail is sent

### Requirement: `accounts/FR-006` — identity mail leaves under the platform's own sending identity

Every email this domain produces — the new-user confirmation, the password
reset, and the organization invitation — MUST be sent from one configured
sending identity, and the address MUST NOT be a literal inside the module that
composes the message.

The configured value is read at send time, not captured at compile time, so a
release can change it without a rebuild. This is the rule
`Lagrange.Accounts.IdentityUrl` already applies to the host these emails link to,
for the same reason: the two are halves of one identity, and a deployment that
could configure the link but not the sender would mail working links from a
domain it does not own.

Evidence: [2026-09-16-deliver-identity-mail-through-unisender](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-16-deliver-identity-mail-through-unisender/specs/accounts/spec.md).

The three senders exist because the copy differs, not because the identity does.
Nothing in this requirement gives a sender its own address.

#### Scenario: an identity email carries the configured sender {#accounts/FR-006/S1}

- **WHEN** any of the three identity emails is sent on a node with a configured
  sending identity
- **THEN** the delivered message's `From` is that identity, address and display
  name, and is the same for all three

#### Scenario: no module names an address of its own {#accounts/FR-006/S2}

- **WHEN** the modules that compose identity mail are read as source
- **THEN** none of them contains an email-address literal

### Requirement: `accounts/FR-007` — an unavailable mail provider costs an email, never an account

Registering an account and delivering the email that confirms it MUST be
separable outcomes. The account's creation MUST commit whatever the mail
provider is doing — unreachable, rate-limiting, refusing the credential, or
simply slow — and the delivery MUST be retried afterwards rather than abandoned
at the first failure.

⚠️ **The refusal to boot is not the fix and MUST NOT be removed by this
requirement's satisfaction.** That check catches one shape of the fault — a
release that never configured a provider — and is silent about every other: an
expired key, an exhausted quota, a provider outage, a DNS record that lapsed. The
fix is that the transaction no longer depends on the provider at all.

The converse MUST be acknowledged rather than hidden: once these are separable,
*registered* stops implying *emailed*, and a person can hold an account whose
confirmation never arrived. Whether the product offers them a way to ask again is
a separate requirement and is deliberately not stated here.

#### Scenario: the account survives a transport that cannot deliver {#accounts/FR-007/S1}

- **WHEN** an account is registered while the mail transport fails every attempt
- **THEN** the account exists and is readable afterwards, and a delivery attempt
  for its confirmation email remains outstanding rather than being discarded

### Requirement: `accounts/FR-008` — the mail provider's credential has one reader and reaches no record

Exactly one module MAY read the mail provider's credential from the environment,
and the name of that environment variable MUST appear in that module and nowhere
else in `apps/`. A node that was given no credential MUST refuse to send,
naming *not configured* as the reason, and MUST NOT open a connection to the
provider to discover that.

The credential MUST NOT be recoverable from anything the platform writes down. A
failed send is recorded — as a job failure, a log line, or both — and the natural
representation of an HTTP failure carries the request that produced it, request
headers included. Every value that reaches such a record MUST therefore have the
credential removed from it first.

This is the rule `design/FR-058` already states for the research provider's
token, applied to the second credential of the same shape, for the two reasons
that module's own documentation gives: one reader is what makes *nothing else
reads it* a claim a source assertion can grade, and `model-access/FR-019` is why
it matters — a launched child inherits only what its launch states, and the
boundary holds only while nothing re-reads the variable somewhere that composes
an environment.

#### Scenario: an unconfigured node refuses without dialling {#accounts/FR-008/S1}

- **WHEN** a send is attempted on a node with no configured credential
- **THEN** it is refused with *not configured* as the reason, and no request is
  made to the provider

#### Scenario: one module names the variable {#accounts/FR-008/S2}

- **WHEN** the sources under `apps/` are searched for the credential's
  environment-variable name
- **THEN** it occurs in exactly one module

#### Scenario: a provider failure carries no credential {#accounts/FR-008/S3}

- **WHEN** a send fails with a provider error that carries the request it made,
  credential included
- **THEN** the value recorded for that failure does not contain the credential

### Requirement: `accounts/FR-009` — a rejected recipient, a refused request and an unreachable provider stay three answers

The outcome of an attempted send MUST distinguish at least four cases, because
the remedy for each belongs to a different person and the retry decision differs:

- **The recipient was rejected.** The provider accepted the request and declined
  that address — invalid, unsubscribed, previously bounced, or complained. The
  request was well-formed and the credential was good. Retrying sends the same
  address to the same verdict, so it MUST NOT be retried, and the reason the
  provider gave MUST be preserved.
- **The request was refused.** The provider rejected the request itself — a
  malformed body or one too large. Nothing about waiting changes the answer; it
  MUST NOT be retried, and it is an operator's problem, not a user's.
- **The credential was refused.** The provider does not accept the key, the
  sending domain, or there is no key configured. The message is well-formed and
  the person did nothing wrong: the operator's correction (a rotated key) is
  what changes the answer, so the message MUST remain due and be held for later
  (`accounts/FR-036`) rather than ended, and every hold MUST be logged so the
  operator sees it.
- **The provider was unreachable.** A rate limit, a server error, a timeout, a
  connection that never opened. This one MUST be retried.

⚠️ **A provider can reject a recipient inside an otherwise successful
response.** A request that carries one address and succeeds at the transport
level may still have delivered to nobody. An implementation that treats a
successful response as a delivery MUST NOT be considered to satisfy this
requirement: the per-recipient verdict, not the response's status, decides
whether that person was mailed.

#### Scenario: a rejected recipient is not a transport failure {#accounts/FR-009/S1}

- **WHEN** the provider accepts the request but declines its only recipient
- **THEN** the outcome names the rejected recipient and the provider's reason,
  and no further attempt is made for that message

#### Scenario: a refused request is not retried {#accounts/FR-009/S2}

- **WHEN** the provider rejects the request itself, such as for a malformed
  body
- **THEN** the outcome is a refusal, distinguishable from a rejected recipient,
  and no further attempt is made

#### Scenario: an unreachable provider is retried {#accounts/FR-009/S3}

- **WHEN** the provider answers with a rate limit, a server error, or does not
  answer at all
- **THEN** the outcome is distinguishable from both a refusal and a rejected
  recipient, and the message remains due for another attempt

#### Scenario: a refused credential is held, not ended {#accounts/FR-009/S4}

- **WHEN** the provider refuses the credential, or none is configured
- **THEN** the outcome is distinguishable from a refusal of the request, the
  message remains due and is held for later, and a warning names the recipient
  and the verdict

### Requirement: `accounts/FR-017` — registering creates an account and admits nobody until the address is confirmed

Registering MUST create the account and MUST NOT start a session. An address
the confirmation add-on has not confirmed MUST NOT be admitted by the password
strategy, whether it presents itself at registration or at a later sign-in, and
the refusal MUST say that the address is unconfirmed rather than that the
credentials are wrong.

Evidence: [2026-09-16-morph-the-front-door-composer-into-identity](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-16-morph-the-front-door-composer-into-identity/specs/accounts/spec.md).

A confirmed address MUST be admitted exactly as before. The gate refuses one
state, not everybody: an account created before this change, whose address is
already confirmed, signs in unchanged.

The first-run local identity path MUST be unaffected. It is how a fresh install
gets its first operator, it is confirmed as it is created, and there is no mail
behind it to confirm it with.

#### Scenario: registering starts no session {#accounts/FR-017/S1}
- **WHEN** a visitor registers with an address nobody holds
- **THEN** the account exists and the request is left with no session

#### Scenario: an unconfirmed address is refused, and told why {#accounts/FR-017/S2}
- **WHEN** an account whose address has not been confirmed presents its correct
  password
- **THEN** it is not admitted, and what comes back says the address is
  unconfirmed rather than that the credentials are wrong

#### Scenario: a confirmed address is admitted {#accounts/FR-017/S3}
- **WHEN** an account whose address has been confirmed presents its correct
  password
- **THEN** it is admitted

#### Scenario: the first-run identity is unaffected {#accounts/FR-017/S4}
- **WHEN** a fresh installation establishes its local identity
- **THEN** that account is usable immediately and is never held behind a
  confirmation it has no way to receive

### Requirement: `accounts/FR-018` — the arrival that admits a visit announces it, carrying a destination and no credential

A request that admits a visit by completing an email step — confirming a new
address, or finishing a password reset — MUST announce that the visit was
admitted, on a channel a surface elsewhere can be listening to. The
announcement is what lets a tab that cannot see this request find out that its
wait is over (`studio/FR-211`).

The announcement MUST carry **where to go and nothing else**. It MUST NOT carry
the token that was redeemed, the address it belonged to, the session that was
created, or any part of a credential. Anything in the payload is available to whoever is
listening, so the payload is a destination.

An announcement nobody is listening for MUST be a no-op. Most confirmations are
not opened beside a waiting tab, and a person completing one MUST NOT be shown
an error because of what some other tab was or was not doing.

#### Scenario: confirming an address announces it {#accounts/FR-018/S1}
- **WHEN** a request confirms a new address and admits the account
- **THEN** an announcement is raised that the visit was admitted, carrying
  where the waiting surface should go

#### Scenario: completing a reset announces it {#accounts/FR-018/S2}
- **WHEN** a request completes a password reset and admits the account
- **THEN** the same announcement is raised

#### Scenario: nobody listening is not an error {#accounts/FR-018/S3}
- **WHEN** such a request completes with no surface listening
- **THEN** it succeeds and the person is admitted as normal

#### Scenario: the announcement names no credential {#accounts/FR-018/S4}
- **WHEN** an announcement of an admitted visit is received
- **THEN** it carries a destination, and carries no token, no address and no
  session identifier

### Requirement: `accounts/FR-019` — one flag decides whether a confirmation link is shown on screen, and it reaches only the surface that registered

A single runtime flag MUST decide whether a registration's confirmation link is
handed to the surface that submitted it. It MUST be read at the moment it is
used rather than compiled in, so that turning it off is a restart and not a
rebuild.

Its default is **on in every environment, production included**. That is a
deliberate, temporary decision taken by the operator on 2026-09-16: the platform has
no mail service it can rely on yet, and an account nobody can confirm is an
account nobody can use.

Evidence: [2026-09-16-morph-the-front-door-composer-into-identity](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-16-morph-the-front-door-composer-into-identity/specs/accounts/spec.md).

The token MUST reach the surface that submitted the registration and nothing
else. It MUST NOT travel on `accounts/FR-018`'s announcement channel, which
stays a destination and no credential — the announcement is readable by
whoever is listening on that topic, and a token there would be a disclosure to
strangers rather than a convenience for the registrant.

With the flag on, confirming MUST NOT depend on mail being delivered at all.
Mail is still attempted, and `accounts/FR-007` already makes a failed send cost
an email rather than an account, so a provider that is unreachable — or absent
— MUST leave the account creatable and confirmable from the link on screen.

With the flag off, registration MUST behave exactly as it does without this
change: the link exists only in the mail.

#### Scenario: the flag is on and the registering surface is given the link {#accounts/FR-019/S1}
- **WHEN** an address registers while the flag is on
- **THEN** the response to that registration carries the confirmation link for
  that account

#### Scenario: the flag is off and nothing carries the link {#accounts/FR-019/S2}
- **WHEN** an address registers while the flag is off
- **THEN** the response carries no confirmation token, and the link exists only
  in the mail that was sent

#### Scenario: the announcement carries no token under either setting {#accounts/FR-019/S3}
- **WHEN** a visit is admitted while the flag is on
- **THEN** the announcement of it carries a destination and no token, exactly
  as `accounts/FR-018/S4` requires with the flag off

#### Scenario: no mail provider is needed to confirm {#accounts/FR-019/S4}
- **WHEN** an address registers while the flag is on and the mail provider
  cannot be reached
- **THEN** the account exists, the link on screen confirms it, and the failed
  send costs an email rather than an account

### Requirement: `accounts/FR-014` — joining by a verified domain is the joiner's own act, needs a confirmed address, and does not re-admit somebody who was withdrawn

A person holding a confirmed address at a domain an active organization has
proved control of, and decided to admit people through, MUST be offered that
organization where the platform already asks them which organization they are
working in. Joining MUST be an act of theirs.

**Signing in MUST NOT grant a membership.** A membership that appeared because
somebody authenticated has no act to attribute it to and no moment at which the
person could be shown what happened; and the platform's own record of
membership changes becomes a record of things nobody did. The offer changes
nothing about what a person is a member of until they take it.

**The address MUST be confirmed.** An unconfirmed address is a string somebody
typed, so a domain rule that honoured one would admit anybody willing to type
`@company.example` — which is the entire protection the domain proof was
bought for. This MUST hold across every way the platform lets somebody
authenticate, including any that confirms an address as a side effect of its
own mechanism.

**A membership MUST NOT be granted into an organization that cannot be
entered.** The platform already refuses to bind a session to an organization
that is provisioning, suspended or offboarding, so a grant into one produces a
membership whose only observable effect is a refusal. Such an organization MUST
NOT be offered.

**A withdrawal MUST outlast the withdrawn person's next sign-in.** ⚠️ Removing
somebody from an organization and having a domain rule offer it back to them is
a removal that does not remove; and because it re-appears on *their* next
sign-in rather than on any act of the organization's, nobody in the
organization would see it happen. The platform MUST therefore remember that a
person was withdrawn from an organization and MUST NOT offer that organization
to them again on the strength of a domain rule.

That memory MUST be liftable by a deliberate re-admission: accepting an
invitation to the organization MUST clear it. An exclusion nothing can lift is
a permanent ban the surface never mentions, created as a side effect of an
ordinary removal.

⚠️ **The memory MUST NOT be derived from the audit log.** The platform's
membership events are append-only and nothing in the system prunes them today;
deriving a live admission decision from them would make the decision depend on
the audit format, and a future prune — the ordinary fate of an unbounded log —
would silently re-open every organization to everybody it had ever removed.

#### Scenario: a colleague joins the organization that is already here {#accounts/FR-014/S1}
- **WHEN** a person with no membership, holding a confirmed address at a domain
  an active organization has proved and opened, is asked which organization
  they are working in
- **THEN** that organization is offered
- **AND** one act of theirs makes them a member of it

#### Scenario: an address nobody has confirmed {#accounts/FR-014/S2}
- **WHEN** the same person's address has not been confirmed
- **THEN** nothing is offered
- **AND** a join attempted anyway is refused, on every way of signing in the
  platform has

#### Scenario: proved but closed, opened but unproved, and not enterable {#accounts/FR-014/S3}
- **WHEN** the domain's claim is proved and joining is off, or joining is on
  and the claim is unproved, or the organization is not active
- **THEN** nothing is offered
- **AND** a join attempted anyway is refused

#### Scenario: somebody who was removed {#accounts/FR-014/S4}
- **WHEN** a person who was withdrawn from an organization signs in again, with
  the domain rule still in force
- **THEN** that organization is not offered to them
- **AND** after they accept an invitation to it, it is offered again

#### Scenario: signing in is not joining {#accounts/FR-014/S5}
- **WHEN** a person the rule would admit signs in and takes no further action
- **THEN** they are a member of nothing

### Requirement: `accounts/FR-020` — a platform role is granted only by an audited operator command, and the curator role reaches no tenant

A user SHALL carry a platform role, either none or `:curator`. It SHALL be granted and revoked only by an operator command run against the deployment, never by any action reachable from the web. Each grant and revocation SHALL write an audit event naming the user, the role, the previous role and the time.

The curator role SHALL authorize exactly what a requirement grants it by name, and nothing else. In particular it SHALL NOT satisfy the platform-admin bypass (`tenancy/FR-006`), and a curator SHALL read and write another tenant's data exactly as any other user does: not at all.

#### Scenario: a grant is audited {#accounts/FR-020/S1}

- **WHEN** the operator grants `:curator` to a user by email
- **THEN** the user's platform role is `:curator`
- **AND** an audit event records the user, `:curator`, the previous role `nil`, and the time

#### Scenario: a curator cannot read another tenant {#accounts/FR-020/S2}

- **WHEN** a curator reads a variant belonging to a tenant they are not a member of
- **THEN** the read returns nothing, as it would for any user

#### Scenario: the web cannot grant a role {#accounts/FR-020/S3}

- **WHEN** any web-reachable action is called with a `platform_role` input
- **THEN** it is refused

### Requirement: `accounts/FR-021` — a revoked role stops working on the next request

A platform role SHALL be read from the user's stored row whenever an action checks it, not carried in a session or token. Revoking it SHALL take effect on the person's next request, without signing them out.

#### Scenario: revocation takes effect without a sign-out {#accounts/FR-021/S1}

- **WHEN** a signed-in curator's role is revoked and they then load another page
- **THEN** their avatar has no Admin badge (`studio/FR-241`), and their session is still signed in

### Requirement: `accounts/FR-010` — a person has a language

A person MUST have a language, and the product MUST know it before they have
typed anything.

It MUST be defaulted from what the browser asked for on first contact, and MUST
be changeable explicitly by the person. An explicit choice MUST outrank the
browser's request from then on, including on a later visit from a browser
asking for something else — a person who chose a language chose it, and a
header is a preference someone else's software expressed on their behalf.

The set of languages MUST be closed, and it MUST be English plus the
languages the product declares. A request for a language the product does
not have MUST resolve to one it does, rather than producing a screen where
some sentences are translated and the rest are not.

The language belongs to the person, not to an organization, a workspace or a
conversation. A person who is a member of several organizations reads one
language across all of them.

#### Scenario: the browser's request is the default {#accounts/FR-010/S1}

- **WHEN** a person is first seen and the browser asks for a supported language
- **THEN** that becomes their language
- **AND** nothing asked them to choose

#### Scenario: a choice outranks the header {#accounts/FR-010/S2}

- **WHEN** a person chooses a language explicitly
- **THEN** it is their language from then on
- **AND** a later request whose browser asks for a different language does not
change it

#### Scenario: the language survives the session {#accounts/FR-010/S3}

- **WHEN** a person returns after their session has ended
- **THEN** they are still reading the language they were reading before

#### Scenario: an unsupported language is decided, not discovered {#accounts/FR-010/S4}

- **WHEN** a browser asks for a language the product does not have
- **THEN** the person is given a supported language
- **AND** no screen mixes a translated sentence with an untranslated one

#### Scenario: a declared language is offered and chosen by its own name {#accounts/FR-010/S5}

- **GIVEN** a product that declares `zh` named "中文"
- **WHEN** a browser asks for `zh-CN`, and the person opens the language list
- **THEN** their language is `zh`
- **AND** the list offers English and "中文", each named in itself

#### Scenario: a language the product stopped declaring reads as English {#accounts/FR-010/S6}

- **GIVEN** a person whose stored language is `ru`, in a product that no longer declares `ru`
- **WHEN** they sign in
- **THEN** they read English and nothing raises
- **AND** their row still holds `ru`, and the unknown value is logged once

### Requirement: `accounts/FR-022` — an operator can lock a user's sign-in without touching their data

An operator SHALL be able to lock and unlock a user's sign-in, with a reason. A locked user SHALL be signed out of every session at once and SHALL NOT sign in by any strategy (password, magic link, remember-me) until unlocked. Their memberships, projects and designs SHALL be unchanged, and the tenants they belong to SHALL keep working for their other members.

The lock and the unlock SHALL each write an audit event naming the operator and the reason.

#### Scenario: a locked user's live session ends {#accounts/FR-022/S1}

- **WHEN** an operator locks a user who has an open studio session
- **THEN** that session's next request is treated as signed out

#### Scenario: a locked user cannot use a magic link {#accounts/FR-022/S2}

- **WHEN** a locked user follows a magic link issued before or after the lock
- **THEN** no session is created

### Requirement: `accounts/FR-023` — an operator can resend a pending invitation, and only a pending one

An operator SHALL be able to resend an invitation that is still pending. Resending SHALL issue a new link and SHALL invalidate the previous one. An accepted, revoked or expired invitation SHALL NOT be resendable.

#### Scenario: resending invalidates the old link {#accounts/FR-023/S1}

- **WHEN** an operator resends a pending invitation and the invitee then opens the original link
- **THEN** the original link is refused and the new one is accepted

### Requirement: `accounts/FR-024` — the house tenant admits only operators' studio accounts, and no customer path reaches one

A membership in the house tenant SHALL be granted only to an operator's studio account (`operators/FR-010`). The platform SHALL refuse every other way into the house tenant:

- an invitation into it;
- a grant naming it for any other user.

Each refusal SHALL change nothing.

A studio account SHALL be refused by every customer sign-in and recovery path: password sign-in, remember-me, password reset and confirmation, and any strategy added later. Registration SHALL refuse the reserved address domain studio accounts use. A request naming a studio account's address SHALL send no mail, issue no token and change no record. It SHALL answer as the same request answers for an address that has no account, so the request does not reveal that the account exists.

#### Scenario: an invitation into the house tenant is refused {#accounts/FR-024/S1}

- **WHEN** an operator's studio account invites a customer's address into the house tenant
- **THEN** the invitation is refused, and no invitation or membership exists

#### Scenario: a customer path does not reach a studio account {#accounts/FR-024/S2}

- **WHEN** a password reset and a password sign-in are each requested for a studio account's address
- **THEN** no token is issued and no mail is sent for that account
- **AND** each answer is the one an unknown address gets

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

### Requirement: `accounts/FR-026` — a completed password reset signs the person in

Setting a new password through a reset link MUST start a session for that
person, and that session MUST be accepted by the next protected request. Every
session the account held before the reset MUST still be ended by it.

#### Scenario: the reset's session reaches a protected page {#accounts/FR-026/S1}
- **WHEN** a person sets a new password through a valid reset link
- **THEN** the response carries a valid session, and the next protected page is
  served rather than redirected to sign in

### Requirement: `accounts/FR-027` — an organization's acts are read a page at a time

The read of one organization's recorded acts (`accounts/FR-003`) SHALL return
them a page at a time, most recent first, and SHALL let the reader continue
from where a page ended. Following pages from the first to the last SHALL
return every act of the organization exactly once, in the order
`accounts/FR-003` states, including acts whose subject has been destroyed.

An organization's history grows for as long as the organization exists, so a
read that returns all of it at once grows with it.

#### Scenario: pages cover every act once {#accounts/FR-027/S1}

- **WHEN** an organization has any number of recorded acts, and acts are
  recorded against another organization
- **THEN** following the pages of the first organization's acts returns each
  of its acts exactly once, most recent first, and none of the other's

### Requirement: `accounts/FR-028` — a customer signs in with a passkey the browser offers from the email field

The studio's sign-in form SHALL let a person who has a passkey for the studio sign in by choosing it from the browser's autofill on the email field (WebAuthn Conditional UI). They SHALL NOT have to press a separate button, type an address or type a password. The form SHALL start the passkey request when it mounts. A browser that does not support Conditional UI SHALL show the password form exactly as before, with no error and no notice.

A passkey sign-in SHALL be accepted only when all of these hold:

- the assertion answers a challenge the server issued to that browser, unused, and less than 5 minutes old;
- its origin is the studio's origin and its relying-party id is the studio's host (`accounts/FR-030`);
- its signature verifies against the public key stored for that credential;
- the credential belongs to an account that may sign in today.

A challenge SHALL be accepted at most once, whether the attempt succeeds or fails. A browser MAY hold several open challenges at once, one per sign-in tab, and each SHALL be accepted only from the browser session it was issued to.

A passkey sign-in SHALL be refused on every path that refuses a password sign-in: a locked account (`accounts/FR-022`), a studio account (`accounts/FR-024`), an account whose address is not confirmed (`accounts/FR-017`). A refused passkey SHALL get the same answer as an unknown passkey, and that answer SHALL leave the password form usable with whatever the person typed. A passkey sign-in SHALL create a session the same way a password sign-in does, with the same lifetime and the same destination (`accounts/FR-015`, `accounts/FR-016`), and a brief held by the session SHALL survive it (`studio/FR-206`).

A successful passkey sign-in SHALL record when the passkey was last used. A signature counter that goes backwards SHALL be logged and SHALL NOT refuse the sign-in, because synced passkeys report no counter.

#### Scenario: picking a passkey signs the person in {#accounts/FR-028/S1}

- **WHEN** a person with a confirmed account and a registered passkey opens sign-in, focuses the email field and picks that passkey
- **THEN** they are signed in and reach the destination a password sign-in reaches
- **AND** no password was entered

#### Scenario: a replayed assertion signs nobody in {#accounts/FR-028/S2}

- **WHEN** an assertion that already signed a person in is posted again, or an assertion is posted for a challenge older than 5 minutes or never issued
- **THEN** no session is created

#### Scenario: a locked account, a studio account and an unknown passkey look alike {#accounts/FR-028/S3}

- **WHEN** a passkey sign-in is attempted by a locked account, by an operator's studio account and with a credential no account holds
- **THEN** no session is created in any of the three
- **AND** the three answers are identical

#### Scenario: a passkey for another origin is refused {#accounts/FR-028/S4}

- **WHEN** an assertion signed for a different origin or relying-party id is posted to the studio's sign-in
- **THEN** no session is created

#### Scenario: a browser without Conditional UI keeps the password form {#accounts/FR-028/S5}

- **WHEN** sign-in is opened in a browser that reports no Conditional UI support
- **THEN** the email and password form works as before and nothing reports an error

#### Scenario: a brief survives a passkey sign-in {#accounts/FR-028/S6}

- **WHEN** a visitor types a brief, is shown sign-in, and signs in with a passkey
- **THEN** the brief is kept as it is after a password sign-in

### Requirement: `accounts/FR-029` — a person manages their own passkeys, and nobody else's

A signed-in person SHALL be able to add a passkey, rename one, list theirs and remove one. Each passkey SHALL have a name the person can change. It SHALL default to a name for the authenticator when one is known, and otherwise to "Passkey" with the date it was added. Adding a passkey SHALL use a discoverable credential (`residentKey: "required"`) so it can be offered from the email field, SHALL exclude the person's existing credentials so one authenticator is not registered twice, and SHALL ask for no attestation.

A person SHALL read, rename and remove only their own passkeys. Removing a passkey SHALL take effect on the next sign-in and SHALL NOT end any session. Removing the last passkey SHALL be allowed, because every account keeps its password. A credential id SHALL belong to at most one account, and a registration that presents a credential id already held SHALL be refused. Adding a passkey SHALL email the account's address that a passkey was added, with a link to the person's passkeys, so a passkey added from a session that was not theirs is seen.

An operator's studio account SHALL NOT be offered passkeys and SHALL be refused when it tries to add one, since it cannot sign in by any customer path (`accounts/FR-024`).

#### Scenario: a person adds, renames and removes a passkey {#accounts/FR-029/S1}

- **WHEN** a signed-in person adds a passkey, renames it and then removes it
- **THEN** after the add their list shows it under its default name, after the rename under the new name, and after the removal not at all
- **AND** after the removal that passkey no longer signs them in

#### Scenario: another person's passkey is out of reach {#accounts/FR-029/S2}

- **WHEN** a signed-in person reads, renames or removes a passkey that belongs to another account, by any id they can supply
- **THEN** the read returns nothing and the rename and removal are refused, and the passkey is unchanged

#### Scenario: a credential id is held once {#accounts/FR-029/S3}

- **WHEN** a registration presents a credential id another account, or the same account, already holds
- **THEN** it is refused and the existing passkey is unchanged

#### Scenario: a studio account gets no passkey {#accounts/FR-029/S4}

- **WHEN** an operator's studio account asks to add a passkey
- **THEN** the request is refused and no passkey exists for it

### Requirement: `accounts/FR-030` — a studio passkey is bound to the studio's own host, which no tenant application shares

The relying-party id of every studio passkey SHALL be the studio's own host, never a parent domain of it. A registration or assertion SHALL be accepted only from the studio's own origin. A page served on any other host, including a tenant application or a preview on a sibling subdomain, SHALL NOT be able to ask the browser for a studio passkey.

The relying-party id and origin SHALL come from the deployment's configured studio URL. A deployment without one SHALL refuse to start passkey ceremonies and SHALL keep password sign-in working, and it SHALL log once that passkeys are off and why.

#### Scenario: the relying-party id is the host, not the domain {#accounts/FR-030/S1}

- **WHEN** the studio is served at `app.example.com` and passkey options are requested
- **THEN** the relying-party id in them is `app.example.com`, not `example.com`

#### Scenario: a sibling host cannot use a studio passkey {#accounts/FR-030/S2}

- **WHEN** an assertion produced with the origin of a tenant application's host is posted to the studio's sign-in
- **THEN** no session is created

#### Scenario: no configured URL turns passkeys off, not sign-in {#accounts/FR-030/S3}

- **WHEN** the deployment has no studio URL configured
- **THEN** the sign-in form starts no passkey request and password sign-in works

### Requirement: `accounts/FR-036` — a provider's daily limit defers a message instead of ending it

When the mail provider answers that its daily sending limit has been reached, the message SHALL remain due. It SHALL NOT be treated as a refusal (`accounts/FR-009`) and SHALL NOT be lost, and it SHALL NOT be retried straight away, because waiting is what changes the answer: it is held for later, at least an hour apart, and not counted against the attempts that bound an ordinary retry. A message that is still limited when it is two days old SHALL end, and the end SHALL be logged with the recipient and the verdict as a refusal is. A refused credential (`accounts/FR-009`) is held the same way, for the same two days. A refusal of the request itself SHALL stay a refusal.

A person who asked for a message and is waiting on it (a password-reset request) SHALL be told that the instructions are on their way, SHALL NOT be told that the message could not be sent, and the message SHALL be queued for later. The answer to a reset request SHALL be the same whether or not the address has an account and whatever the provider answers, so it tells nothing about either.

#### Scenario: the daily limit is held for later {#accounts/FR-036/S1}

- **WHEN** the provider answers that its daily limit is reached for a queued identity message
- **THEN** the job is held for at least an hour, not cancelled and not retried at once, and the adapter's answer is the unreachable one, not a refusal

#### Scenario: a limit that outlasts two days ends the message, logged {#accounts/FR-036/S2}

- **WHEN** the provider still answers its daily limit for a message more than two days old
- **THEN** the message ends as cancelled and a warning names the recipient and the verdict; one younger than two days is still held

#### Scenario: a person waiting on the mail is told it is queued {#accounts/FR-036/S3}

- **WHEN** a password-reset request is made for a registered address while the provider answers its daily limit
- **THEN** the request is answered as a request for an unregistered address is, not as failed, and the mail is queued to be sent at least an hour later

#### Scenario: any other refusal is still a refusal {#accounts/FR-036/S4}

- **WHEN** the provider refuses the request itself (a malformed body or one too large), which is neither its daily limit nor a refused credential
- **THEN** the job is cancelled, a synchronous send answers the refusal, and nothing is queued

#### Scenario: the reset form says it is on its way {#accounts/FR-036/S5}

- **WHEN** a person submits the reset form while the provider answers its daily limit, over the socket or without JavaScript
- **THEN** the page says the instructions are on their way, does not say they could not be sent, and the mail waits in the queue

### Requirement: `accounts/FR-032` — an identity mail stays due for as long as its link works

An identity email (a confirmation, a password reset, an invitation) whose
delivery failed because the provider could not be reached MUST remain due and
be attempted again for as long as the link it carries works. The wait between
attempts MUST NOT exceed thirty minutes, so that a provider that comes back is
used within that. A message whose link has stopped working MUST NOT be sent.

The last attempt to fail MUST be recorded naming the recipient who will not be
mailed, as a refusal already is: that record is the only signal that a person
registered and was never mailed.

This sets the length of the retry that `accounts/FR-007` requires and
`accounts/FR-009/S3` leaves open. It does not change which answers are retried:
a refused request and a rejected recipient stay terminal
(`accounts/FR-009/S1`, `accounts/FR-009/S2`).

A provider outage of a few minutes is the ordinary case, and the person who
registered during it is waiting on a panel that says mail was sent
(`studio/FR-211`).

#### Scenario: the schedule outlasts the link {#accounts/FR-032/S1}

- **WHEN** an identity mail is queued and the provider stays unreachable
- **THEN** the attempts the job is allowed, at the waits it takes, run for at
  least as long as the shortest link an identity mail carries works, and a
  message that has failed five times is still due

#### Scenario: no wait between attempts passes half an hour {#accounts/FR-032/S2}

- **WHEN** the wait after any attempt of an identity mail is read
- **THEN** it is at most thirty minutes, and the first is at most one minute

#### Scenario: a message whose link has died is not sent {#accounts/FR-032/S3}

- **WHEN** an identity mail is attempted after the link it carries has stopped
  working, and the provider would accept it
- **THEN** it is cancelled unsent and logged with its recipient; the same mail
  attempted while its link works is sent

#### Scenario: the last failed attempt names its recipient {#accounts/FR-032/S4}

- **WHEN** the last attempt an identity mail is allowed fails with the provider
  unreachable
- **THEN** a warning names the recipient and says the message will not be
  retried; an earlier failed attempt writes no such line

### Requirement: `accounts/FR-035` — a resend replaces an invitation once

An invitation SHALL be replaced by a resend at most once (`accounts/FR-023`). A resend of an invitation that has already been replaced or accepted SHALL be refused with the reason it was replaced or accepted, SHALL create no invitation, SHALL send no mail and SHALL change nothing. This holds when the resend comes from a page that still showed the invitation as pending, and when two resends arrive at the same moment: the first replaces it and the second is refused. Exactly one invitation SHALL be pending for the address and organization afterwards.

The operator who was refused SHALL be told that the invitation was already resent, and the page SHALL show the invitations as they now are.

Why: the operator's page keeps the invitation as it read it, and a resend validated against that copy replaced the invitation a second time and left the first replacement valid.

#### Scenario: a second resend from a stale copy is refused {#accounts/FR-035/S1}

- **WHEN** an invitation is resent and the same invitation, as it was read before the first resend, is resent again
- **THEN** the second resend is refused as replaced, the first replacement is the only pending invitation for the address, and no second mail is queued

#### Scenario: two resends at once make one replacement {#accounts/FR-035/S2}

- **WHEN** two resends of one pending invitation are made at the same moment
- **THEN** one succeeds and one is refused as replaced, and exactly one invitation is pending afterwards

#### Scenario: the second tab is told, and its list is refreshed {#accounts/FR-035/S3}

- **WHEN** an operator presses Resend, in a page opened before the invitation was resent elsewhere
- **THEN** the dialog says the invitation was already resent, and the page lists the one pending invitation as it is now

### Requirement: `accounts/FR-031` — notification mail leaves under the same sending identity as identity mail

Every notification email this domain produces (a member joined, a run failed, an environment stopped) MUST be sent from the one configured sending identity of `accounts/FR-006`, read at send time, and no module that composes a notification mail MAY contain an email-address literal.

A notification sent from an address the provider has not confirmed is refused by the provider and never reaches the person who asked for it; the identity is the one address whose domain is authorized to send.

#### Scenario: a notification carries the configured sender {#accounts/FR-031/S1}

- **WHEN** a member-joined, a run-failure or an environment-stopped notification is sent on a node with a configured sending identity
- **THEN** each delivered message's `From` is that identity, address and display name

#### Scenario: no notification module names an address of its own {#accounts/FR-031/S2}

- **WHEN** the modules under `accounts/notification/` are read as source
- **THEN** none of them contains an email-address literal

### Requirement: `accounts/FR-033` — a password refused for its length is not also said to differ

A registration or reset whose password is refused SHALL NOT also say the password and its confirmation differ, because the comparison was made against a password that was not accepted. The refusal that names the password SHALL be the one the person is told. A confirmation that is empty SHALL still be asked for, and passwords that differ SHALL still be said to differ once the password itself is acceptable.

#### Scenario: identical short passwords are said to be short {#accounts/FR-033/S1}

- **WHEN** a visitor registers with the same password shorter than the minimum length in both fields
- **THEN** the form says, under the password field, how long a password must be
- **AND** it does not say the passwords do not match

#### Scenario: without JavaScript the same words come back {#accounts/FR-033/S2}

- **WHEN** that form is posted without JavaScript and refused
- **THEN** the words returned to the form name the length and not a mismatch

#### Scenario: passwords that differ are still said to differ {#accounts/FR-033/S3}

- **WHEN** a visitor registers with an acceptable password and a confirmation that differs
- **THEN** the form says, under the confirmation field, that the passwords do not match

### Requirement: `accounts/FR-034` — completing a reset that first confirms an address adopts the browser's language

When completing a password reset is what first confirms an account's address, the language the browser asked for on that request SHALL become the person's language, as it does when the mailed confirmation link is followed (`accounts/FR-010`). A reset completed by an account whose address was already confirmed SHALL NOT change its language, so a language the person chose is never overwritten by a later request's header.

#### Scenario: a reset that confirms the address adopts the browser's language {#accounts/FR-034/S1}

- **WHEN** a person whose address was never confirmed completes a password reset from a browser asking for Russian
- **THEN** their language is Russian and the address is confirmed

#### Scenario: a person's language survives a later reset {#accounts/FR-034/S2}

- **WHEN** a person whose address is confirmed and whose language is their own choice completes a reset from a browser asking for a different language
- **THEN** their language is unchanged

#### Scenario: the mailed link still adopts {#accounts/FR-034/S3}

- **WHEN** a person follows the mailed confirmation link from a browser asking for Russian
- **THEN** their language is Russian

### Requirement: `accounts/FR-037` — a guidance preference is the person's own, and no record means guidance is on

A person's answer to "open this kind of guide for me" is theirs alone. It SHALL
be read and written only by that person, and it names no organization: the same
answer holds in every organization they belong to.

No record for a kind SHALL read as that kind being on. Nothing falls back to a
platform or organization default, and a person who has never touched the
setting is guided.

Setting the same kind again SHALL update the one record, never add a second.

#### Scenario: nobody reads or writes another person's preference {#accounts/FR-037/S1}
- **WHEN** one person has switched a kind off
- **AND** another person, in the same organization, reads guidance preferences and tries to set the first person's
- **THEN** the read returns none of the first person's records
- **AND** the write is refused

#### Scenario: no record is on, and setting twice is one record {#accounts/FR-037/S2}
- **WHEN** a person with no guidance record is asked which kinds are off
- **THEN** none are
- **AND WHEN** they switch one kind off twice
- **THEN** exactly one record exists for that kind and it reads off

### Requirement: `accounts/FR-038` — an API token's secret is shown once and authenticates only while live

A tenant member SHALL be able to issue an API token for their tenant with
a name, scopes from a fixed vocabulary and an optional expiry. The secret
SHALL be at least 32 bytes, SHALL begin with the token's stored prefix,
SHALL be returned once at issue, and SHALL NOT be stored. Authenticating
with the exact secret SHALL succeed while the token is neither revoked nor
expired, and SHALL record `last_used_at`. Any other string SHALL fail.

#### Scenario: the secret authenticates and is stored nowhere {#accounts/FR-038/S1}
- **WHEN** a member issues a token and a client authenticates with its secret, and with strings that differ from it by one character
- **THEN** the stored row does not contain the secret, the exact secret authenticates and sets `last_used_at`, and no near miss authenticates

#### Scenario: a revoked or expired token does not authenticate {#accounts/FR-038/S2}
- **WHEN** one token is revoked and another was issued with an expiry in the past
- **THEN** neither secret authenticates, and the revoked row records when

### Requirement: `accounts/FR-039` — a tenant's tokens are invisible to other tenants

Listing and revoking API tokens SHALL be confined to the tenant the
tokens belong to.

#### Scenario: another tenant cannot list or revoke a token {#accounts/FR-039/S1}
- **WHEN** a member of another tenant lists tokens and tries to revoke one of the first tenant's
- **THEN** the list is empty, the revoke is refused, and the token still authenticates

### Requirement: `accounts/FR-042` — a notification can carry one action, and it only opens a page

A notification MAY carry one action: a label and a path within the
release's site. A channel adapter SHALL render it in the way its channel
does: in email as a link, and on a messenger as a button that opens the
path. Following it SHALL require the person's session like any other
page. An action SHALL never make a decision without that page.

#### Scenario: a checkpoint action is a link in the mail {#accounts/FR-042/S1}
- **WHEN** a notification with the action "Review" and the path of a checkpoint is delivered by email
- **THEN** the mail holds one link to that path on the release's host, and the path asks for the person's session

### Requirement: `accounts/FR-040` — a person links a Telegram chat with a one-time link, and the link is theirs alone

When the release sets a Telegram bot, a person's settings SHALL offer a
link to the bot carrying a one-time token that expires after 15 minutes.
When Telegram reports `/start` with an unexpired, unused token from a
private chat, that chat SHALL become the person's Telegram address. The
token SHALL then be spent, and the person's open settings page SHALL show
the link without a reload. A spent, expired or unknown token SHALL get a
reply in the bot saying the link has expired, and SHALL link nothing.
Linking again SHALL replace the person's previous chat. A release with no
bot SHALL offer no Telegram option on any page.

#### Scenario: a fresh token links the chat {#accounts/FR-040/S1}
- **WHEN** a person opens the bot link from settings and Telegram reports `/start` with its token from a private chat
- **THEN** that chat is the person's Telegram address, and the open settings page shows it as linked

#### Scenario: a token works once {#accounts/FR-040/S2}
- **WHEN** a second chat sends `/start` with a token another chat has already used
- **THEN** nothing is linked, the second chat is told the link has expired, and the first link stands

#### Scenario: no bot, no option {#accounts/FR-040/S3}
- **WHEN** a release without a bot token renders the settings page
- **THEN** the page shows no Telegram option

### Requirement: `accounts/FR-041` — a person chooses per subject which channels reach them

A notification preference SHALL name a channel as well as a subject. A
notification SHALL be delivered on every channel the person enabled for
its subject, and on email when the person has no record for that subject.
A channel the person has not linked SHALL be offered in settings only as
a prompt to link it. A preference SHALL name only a channel the release
has an adapter for; a stored channel the release no longer has SHALL
still read, and SHALL deliver nothing.

#### Scenario: Telegram only {#accounts/FR-041/S1}
- **WHEN** a person who enabled Telegram and disabled email for a subject is notified of it
- **THEN** one Telegram message is sent and no email

#### Scenario: no record means email {#accounts/FR-041/S2}
- **WHEN** a person with a linked chat and no preference for a subject is notified of it
- **THEN** one email is sent and no Telegram message

#### Scenario: a channel without an adapter is refused on write and tolerated on read {#accounts/FR-041/S3}
- **WHEN** a release configured with email alone is asked to save a Telegram preference, and holds an older Telegram preference row
- **THEN** the save is refused naming the channel, the older row reads without error, and its subject is delivered by email

### Requirement: `accounts/FR-043` — a blocked bot or `/stop` unlinks, and the person's subjects fall back to email

When Telegram answers a send with the bot blocked or the chat gone, or
the person sends `/stop`, the link SHALL be disabled with that reason.
While the person has no enabled link, every subject they had on Telegram
SHALL go by email, and the message that failed SHALL be sent by email
once. The person SHALL be able to unlink from settings, with the same
effect.

#### Scenario: a blocked bot falls back to email {#accounts/FR-043/S1}
- **WHEN** a Telegram send to a person's chat is answered with 403 "bot was blocked by the user"
- **THEN** the link is disabled with reason `blocked`, the same notification is emailed once, and the next one for that subject is emailed

#### Scenario: `/stop` unlinks {#accounts/FR-043/S2}
- **WHEN** the person sends `/stop` to the bot
- **THEN** the link is disabled with reason `stopped`, the bot confirms once, and settings shows Telegram as not linked

### Requirement: `accounts/FR-044` — Telegram updates are accepted only with the bot's secret

Telegram updates SHALL arrive through the inbound webhook source
`telegram`. An update without the secret token header the release set
when registering the webhook SHALL be refused with 401, and SHALL change
nothing. An update SHALL be handled once by its `update_id`.

#### Scenario: a forged update changes nothing {#accounts/FR-044/S1}
- **WHEN** a request with a valid `/start` token but a wrong secret header arrives
- **THEN** it is answered 401 and nothing is linked

#### Scenario: a repeated update is handled once {#accounts/FR-044/S2}
- **WHEN** Telegram delivers the same `update_id` twice
- **THEN** the second delivery is acknowledged and changes nothing

### Requirement: `accounts/FR-045` — linking a chat switches it on for the subjects the product marks urgent

When a person links a chat, every subject the product declares urgent
SHALL be enabled on that channel for the person in each of their
organizations, unless the person already has a record for that subject
and channel. The link confirmation SHALL list those subjects, each with
a switch to turn it off. Other subjects SHALL keep their channels. A
product that declares no urgent subject SHALL change no preference on
link.

#### Scenario: an urgent subject goes to the new chat {#accounts/FR-045/S1}
- **WHEN** a person with no preferences links a chat in a release whose product marks `step_waiting` urgent
- **THEN** `step_waiting` is enabled on Telegram and still on email, the confirmation lists it with a switch, and every other subject is unchanged

#### Scenario: a choice the person made stands {#accounts/FR-045/S2}
- **WHEN** a person who disabled Telegram for `step_waiting` unlinks and links again
- **THEN** `step_waiting` stays disabled on Telegram

### Requirement: `accounts/FR-046` — Telegram shows a notification's action as a URL button

A notification delivered on Telegram that carries an action
(`accounts/FR-042`) SHALL show it as one button that opens the action's
path on the release's host. The button SHALL be a URL button and never a
callback button, so pressing it decides nothing in Telegram.

#### Scenario: a checkpoint button opens the checkpoint {#accounts/FR-046/S1}
- **WHEN** a notification with the action "Review" and the path of a checkpoint reaches Telegram
- **THEN** the message has one URL button to that path on the release's host, and no callback button

### Requirement: `accounts/FR-047` — any product's members manage the organization and land on its home

The platform SHALL let a product's members list members, invite an
address, remove a member and rename the organization, with the same
checks the app builder makes: an address that already belongs or is
already invited is refused with that reason. Picking, joining or creating
an organization and accepting an invitation SHALL land the person on the
home the product declares.

#### Scenario: an invitation in a second product lands on its home {#accounts/FR-047/S1}
- **GIVEN** a product that declares its home as `/projects`, and an owner of organization O
- **WHEN** the owner invites an address, invites it again, and the invited person accepts
- **THEN** the second invitation is refused as already invited, the accept lands on `/projects` bound to O, and O's members list the person

### Requirement: `accounts/FR-048` — notification preferences offer the product's declared subjects

A member's notification preferences SHALL offer exactly the subjects the
product declares plus the platform's own, and the settings page SHALL
list them. Setting a preference for any other subject SHALL be refused
without writing.

#### Scenario: a second product's settings list its subjects and refuse another product's {#accounts/FR-048/S1}
- **GIVEN** a product that declares `step_waiting` and `run_completed`
- **WHEN** a member opens notification settings and then sets `environment_stopped`
- **THEN** the page lists `step_waiting`, `run_completed` and `member_joined` and not `environment_stopped`, and the set is refused with no preference written

### Requirement: `accounts/FR-049` — repeated sign-in, reset and registration attempts are held back for a while

Every sign-in, password-reset request and registration SHALL be counted, through the forms and when posted directly alike, and an attempt past a limit SHALL be refused before it is tried, with the time to wait stated in seconds or whole minutes. A refused attempt SHALL NOT be counted. Nothing SHALL be held back for longer than an hour.

The limits SHALL be:

| Attempt | Per address and client | Per address | Per client |
|---|---|---|---|
| sign-in | 5 a minute, 10 in 15 minutes, 20 an hour | 50 an hour | 200 an hour |
| reset request | 1 a minute, 3 in 15 minutes | 5 an hour | 50 an hour |
| registration | -- | -- | 10 in 15 minutes, 20 an hour |

The client SHALL be the connecting address, or, when the connection comes from the host's own front proxy, the address that proxy appended to `x-forwarded-for`. A forwarded address from any other peer SHALL be ignored.

A browser that has signed in to an address SHALL be remembered for a year in a signed cookie, and the per-address limit SHALL NOT apply to it, so others guessing at an address cannot lock its owner out. A sign-in that proves the password SHALL clear that address's counts.

#### Scenario: the sixth sign-in a minute is held back {#accounts/FR-049/S1}

- **WHEN** one client tries to sign in to one address six times within a minute
- **THEN** the sixth is refused with a wait of at most a minute, without being tried, and a sign-in to that address from another client is still tried

#### Scenario: a direct post is held back as the form is {#accounts/FR-049/S2}

- **WHEN** a client has used up its reset requests for an address and posts another to the reset route directly
- **THEN** it is answered with a `retry-after` header and the wait, and no second reset mail is queued

#### Scenario: the owner's browser is not locked out by strangers {#accounts/FR-049/S3}

- **WHEN** an address has had fifty sign-ins from other clients within the hour, and a browser that signed in to it before tries again
- **THEN** that browser's sign-in is tried

#### Scenario: a forwarded address is believed only from the front proxy {#accounts/FR-049/S4}

- **WHEN** a request carrying `x-forwarded-for: 203.0.113.9` connects from the loopback address, and another carrying the same header connects from `198.51.100.2`
- **THEN** the first is counted as `203.0.113.9` and the second as `198.51.100.2`

### Requirement: `accounts/FR-050` — binding to an organization is refused to a non-member by every path

A session SHALL be bound to one organization at a time. Binding to an
organization the user is not a member of SHALL be refused by every path that
can bind: the request pipeline, a hand-constructed request and a socket
reconnect. The refusal SHALL never fall back to another organization.

#### Scenario: a hand-constructed request naming a non-membered organization is refused {#accounts/FR-050/S1}
- **WHEN** a signed-in user names an organization they are not a member of
- **THEN** the request is refused and the session stays unbound

#### Scenario: a reconnect after the membership was withdrawn is refused {#accounts/FR-050/S2}
- **WHEN** a membership is withdrawn while the user's socket is down and the socket reconnects
- **THEN** the reconnect is refused and no scope is built

### Requirement: `accounts/FR-051` — the default organization is decided by the number of memberships

When the session names no organization, a single membership SHALL bind
without asking, none SHALL refuse with a stated outcome and not a default,
and several SHALL leave the choice to the person.

#### Scenario: a single membership binds {#accounts/FR-051/S1}
- **WHEN** a user with exactly one membership has no organization named in the session
- **THEN** that organization is the default

#### Scenario: no membership is refused, not defaulted {#accounts/FR-051/S2}
- **WHEN** a user with no membership has no organization named in the session
- **THEN** the binding is refused as `no_memberships` and nothing is created

#### Scenario: several memberships ask {#accounts/FR-051/S3}
- **WHEN** a user with several memberships has no organization named in the session
- **THEN** the binding is refused as `organization_not_chosen`

### Requirement: `accounts/FR-052` — switching organizations leaves nothing of the old one reachable

Binding is per session. After a session switches from one organization to
another, nothing of the first SHALL be reachable from it, and two sessions of
one user bound to two organizations SHALL not see each other's data.

#### Scenario: the old organization's project is not reachable by its identifier {#accounts/FR-052/S1}
- **WHEN** a session switches from organization A to B and requests A's project by its identifier
- **THEN** the project is not served

#### Scenario: two sessions of one user do not cross {#accounts/FR-052/S2}
- **WHEN** one user holds a session bound to A and another bound to B
- **THEN** each sees only its own organization's data

### Requirement: `accounts/FR-053` — a withdrawn membership stops an open session

Withdrawing a membership SHALL stop the user's open session in that
organization within five seconds, without a reload. An organization leaving
`active` SHALL stop it with a reason distinct from a withdrawal. Sessions
bound to another organization SHALL be unaffected. A membership state the
session cannot determine SHALL fail toward refusal.

#### Scenario: a withdrawal stops the open session {#accounts/FR-053/S1}
- **WHEN** a membership is withdrawn while the user's session in that organization is open
- **THEN** the session stops within five seconds with no action from the user

#### Scenario: a session bound elsewhere keeps serving {#accounts/FR-053/S2}
- **WHEN** a membership in organization A is withdrawn
- **THEN** the same user's session bound to organization B keeps serving

#### Scenario: a withdrawal and a suspension give distinct reasons {#accounts/FR-053/S3}
- **WHEN** a session stops because of a withdrawal, and another because its organization left `active`
- **THEN** the two reasons differ

#### Scenario: an indeterminate state refuses {#accounts/FR-053/S4}
- **WHEN** a session has no scope to decide its membership by
- **THEN** it is halted

### Requirement: `accounts/FR-054` — membership decides only whether a scope may be built

Membership SHALL decide whether a scope may be built and SHALL filter no
data. Identity resources (users, memberships) SHALL never be tenant-scoped.

#### Scenario: identity resources are not tenant-scoped {#accounts/FR-054/S1}
- **WHEN** the multitenancy strategy of `Lagrange.Accounts.User` and `Lagrange.Accounts.Membership` is read
- **THEN** neither is tenant-scoped

### Requirement: `accounts/FR-055` — the unavailable page offers organization creation

The 503 page shown to an account whose only organization is provisioning
SHALL carry the creation form, so the person is never left without a way
forward.

#### Scenario: the 503 carries the creation form {#accounts/FR-055/S1}
- **WHEN** an account with one provisioning organization is refused with a 503
- **THEN** the page holds the organization creation form

### Requirement: `accounts/FR-056` — a platform member action asks the product's authority

When the product declaration names an authority, every platform action
that admits an organization's members (inviting, withdrawing a membership and reading
the organization's members, invitations and events) SHALL be authorized
only when the actor is a member and the authority answers `true` for the
actor, the organization, the action and, for a withdrawal, the membership
withdrawn. With no authority named, these actions SHALL behave as
`accounts/FR-047` states. The operator bypass SHALL not consult the
authority.

#### Scenario: a member the product refuses cannot invite {#accounts/FR-056/S1}
- **GIVEN** a product whose authority answers `false` for `:invite` by a member M of organization O
- **WHEN** M invites an address to O
- **THEN** the invitation is refused, no invitation row is written, and another member the authority allows can invite the same address

#### Scenario: no authority keeps every member able to act {#accounts/FR-056/S2}
- **GIVEN** a product that names no authority
- **WHEN** any member of O invites an address
- **THEN** the invitation is written

#### Scenario: a member the product refuses can still leave {#accounts/FR-056/S3}
- **GIVEN** a product whose authority answers `false` for every `:withdraw` by member M of O
- **WHEN** M withdraws M's own membership
- **THEN** the membership is withdrawn and the authority is not called, and M withdrawing another member of O is refused

### Requirement: `accounts/FR-057` — the authority fails closed

An authority call that raises, exits or returns anything other than
`true` SHALL refuse the action. The refusal SHALL be a
field-free error that names neither the product's roles nor the reason
the authority gave, and SHALL be logged for operators with the action and
the organization.

#### Scenario: a raising authority refuses {#accounts/FR-057/S1}
- **GIVEN** an authority that raises for `:withdraw`
- **WHEN** a member withdraws another member
- **THEN** the withdrawal is refused, the membership remains, and the operator log names `:withdraw` and the organization

### Requirement: `accounts/FR-058` — the product is told of each grant inside the grant's transaction

When a membership is granted, whether by creating an organization,
or accepting an invitation, the
platform SHALL call the authority's grant callback with the membership and
the way it was granted, inside the grant's transaction. A callback that
fails SHALL roll the grant back, so no membership exists without what the
product wrote for it.

#### Scenario: the creator's role is written with the organization {#accounts/FR-058/S1}
- **GIVEN** an authority whose grant callback writes an owner role for a membership granted by creation
- **WHEN** a person creates an organization
- **THEN** the membership and the owner role are both written, and when the callback fails neither is

### Requirement: `accounts/FR-059` — a product lists the sign-in methods it offers, and the rest are off

A product declaration MAY list its sign-in methods (`:password`,
`:passkey`) and whether a person may register without an invitation. A method not listed SHALL be unreachable on every surface:
its routes SHALL answer as an unknown path does, and its actions SHALL
refuse. With no list, both methods and registration SHALL stay on.

#### Scenario: an unlisted passkey cannot start a session {#accounts/FR-059/S1}
- **GIVEN** a product that lists only `:password`
- **WHEN** a request reaches the passkey sign-in route, or calls the passkey sign-in action
- **THEN** the route answers as an unknown path, the action refuses, and no session starts

#### Scenario: no list keeps every method on {#accounts/FR-059/S2}
- **GIVEN** a product that lists no sign-in methods
- **WHEN** a person signs in with a password, and the passkey sign-in route is asked for a challenge
- **THEN** a session starts as it does today, and the passkey route answers as it does today

#### Scenario: closed registration still admits an invited person {#accounts/FR-059/S3}
- **GIVEN** a product that does not allow registration without an invitation
- **WHEN** a person opens the registration route, and another person accepts an invitation as a new account
- **THEN** the registration route answers as an unknown path, and the invited person's account is created

### Requirement: `accounts/FR-060` — binding to an organization asks the product's authority

When the product's authority (`accounts/FR-056`) answers `admit/2`,
binding a session to an organization SHALL ask it whether to admit, to
require a password change first, or to refuse with the product's message. A refused binding SHALL
leave the person signed in and unbound, with the message shown. A
password change required SHALL complete the binding only after a new
password the authority accepts. The operator bypass SHALL NOT ask the
authority. When the authority refuses an organization, a session already bound
to it SHALL end at its next request.

#### Scenario: a closed organization refuses a member and admits an operator {#accounts/FR-060/S1}
- **GIVEN** an authority that refuses organization O with the message "Closed for maintenance"
- **WHEN** a member of O binds to O, and then an operator binds to O
- **THEN** the member is unbound and sees the message, and the operator is bound

#### Scenario: an aged password is changed before the binding completes {#accounts/FR-060/S2}
- **GIVEN** an authority that answers `:change_password` for member M of O
- **WHEN** M binds to O
- **THEN** M is shown the password change, is not bound to O until a new password passes, and is bound to O after it does

#### Scenario: closing ends a bound session {#accounts/FR-060/S3}
- **GIVEN** member M's session bound to O, and the authority starts refusing O
- **WHEN** M's session sends its next request
- **THEN** the session is no longer bound to O, and M sees the authority's message

### Requirement: `accounts/FR-061` — a new password is judged by the product for each organization

When the product's authority answers `judge_password/2`, a new password
set by registration, reset or change SHALL be judged by it for each
organization the person belongs to. The first refusal SHALL refuse the
password and SHALL be shown as a message on the password field, and the
stored password SHALL be unchanged.

#### Scenario: a password one organization refuses is not set {#accounts/FR-061/S1}
- **GIVEN** person P in organizations O1 and O2, and an authority that refuses passwords under 12 characters for O2 only
- **WHEN** P changes the password to a 10-character one
- **THEN** the change is refused with the authority's message on the password field, and P's old password still signs in

### Requirement: `accounts/FR-062` — a bound session ends after the organization's idle limit

When the product's authority gives an organization an idle limit, a
session bound to it SHALL end once no request from the person has
arrived for that long. A request or a LiveView event the person sends
SHALL count; a heartbeat or a server push SHALL NOT. The next request
SHALL go to sign-in and, after it, return to the requested page.

#### Scenario: an idle session ends and returns after sign-in {#accounts/FR-062/S1}
- **GIVEN** organization O with an idle limit of 15 minutes, and member M's session bound to O
- **WHEN** M sends no request for 16 minutes and then opens a page of O
- **THEN** M is sent to sign-in, and after signing in lands on that page

#### Scenario: a heartbeat does not keep a session alive {#accounts/FR-062/S2}
- **GIVEN** the same session with a LiveView open and sending only heartbeats
- **WHEN** 16 minutes pass
- **THEN** the session has ended

### Requirement: `accounts/FR-063` — each binding and how it ended is told through telemetry

The platform SHALL emit a telemetry event for each binding, each refused
binding and each ended binding, with the organization, the person and,
for a refusal or an end, the reason (sign-out, idle, refused by the
product, withdrawn membership, switch). A binding that ends SHALL emit
`[:lagrange, :accounts, :binding, :ended]` with its reason. A product
keeps its journal by attaching a handler to these events.

#### Scenario: an idle end reaches the journal {#accounts/FR-063/S1}
- **GIVEN** a handler that keeps every binding event it is told of
- **WHEN** member M binds to O and the session ends for idleness
- **THEN** the handler was told of the binding and of its end with reason `idle`, both naming M and O

### Requirement: `accounts/FR-064` — a refused sign-in says nothing about whether the account exists

A refused password sign-in SHALL give one answer, whether the address
has no account or the password is wrong: the same message, the same
status and the same page. The answer SHALL NOT say which organizations
the person belongs to; that is shown only after a correct password.

#### Scenario: an unknown address and a wrong password answer alike {#accounts/FR-064/S1}
- **GIVEN** an account for `a@example.com`, and no account for `b@example.com`
- **WHEN** one sign-in sends `a@example.com` with a wrong password and another sends `b@example.com` with any password
- **THEN** both answers carry the same message and the same status, and neither creates a session

### Requirement: `accounts/FR-065` — changing one's own password ends the person's other sessions and keeps this one

Changing one's own password SHALL require the current password. On a
change, every other session of the person SHALL end, in every
organization, and the session that made the change SHALL stay signed in
and bound where it was. A refused change SHALL leave the password and
every session as they were.

#### Scenario: the other sessions end, this one stays {#accounts/FR-065/S1}
- **GIVEN** person P signed in on two sessions, one bound to O1 and one bound to O2
- **WHEN** P changes the password on the first, giving the correct current password
- **THEN** the second session's next request goes to sign-in, and the first stays bound to O1

#### Scenario: a wrong current password changes nothing {#accounts/FR-065/S2}
- **GIVEN** the same two sessions
- **WHEN** P changes the password giving a wrong current password
- **THEN** the change is refused on the current-password field, the old password still signs in, and both sessions stay

### Requirement: `accounts/FR-066` — an organization's bound sessions are listed to it and ended one at a time

The platform SHALL record for each session bound to an organization its
person, its start and the time of the person's last request. A member whom the product's access model lets manage
sessions SHALL see and end the sessions bound to their organization;
every member SHALL see and end their own sessions bound to it. No member
SHALL see or end a session bound to another organization. An ended
session SHALL close its open live pages at once, its next request SHALL
go to sign-in, and its end SHALL be told with the reason
`ended_by_member` and the member who ended it (`accounts/FR-063`).

#### Scenario: a manager ends a member's session {#accounts/FR-066/S1}
- **GIVEN** member K with a live page open in a session bound to O, and member A of O whom the access model lets manage sessions
- **WHEN** A ends K's session
- **THEN** K's live page closes without K acting, K's next request goes to sign-in, and the end is told with reason `ended_by_member` naming A

#### Scenario: a member sees only their own sessions {#accounts/FR-066/S2}
- **GIVEN** member K of O, not allowed to manage sessions, with sessions on two devices, and another member's session bound to O
- **WHEN** K lists sessions and ends the one on the second device
- **THEN** the list holds only K's two sessions, and the second one has ended

#### Scenario: another organization's session is out of reach {#accounts/FR-066/S3}
- **GIVEN** person P with one session bound to O1 and one bound to O2, and a manager of O1
- **WHEN** the manager lists sessions and asks to end P's session bound to O2 by its id
- **THEN** the list holds only P's O1 session, and the request to end the O2 one is refused as not found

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

### Requirement: `accounts/FR-087` - an in-app notification is kept in the person's inbox, once per case

When a release declares the `:in_app` channel, a notification delivered on it
SHALL be kept as an entry in the recipient's inbox for that organization,
with its subject, what it is about, its title, its body and its action
(`accounts/FR-042`). A notification that carries a case key SHALL update the
person's entry with the same subject and case key, replacing its text and
marking it unread, instead of adding an entry. The in-app channel SHALL need
no linked address, and SHALL be offered for every subject like any declared
channel (`accounts/FR-041`).

#### Scenario: a first notification adds an unread entry {#accounts/FR-087/S1}
- **GIVEN** a release that declares `:in_app`, and a member who enabled it for subject `report_failed`
- **WHEN** the member is notified of `report_failed` about report R
- **THEN** their inbox holds one unread entry for `report_failed` about R with the sender's title and body

#### Scenario: the same case updates its entry {#accounts/FR-087/S2}
- **GIVEN** the entry of S1 with case key `report:R`, read by the member
- **WHEN** the member is notified again with case key `report:R` and a new title
- **THEN** the inbox still holds one entry for that case, with the new title, unread

#### Scenario: no in-app channel, no inbox {#accounts/FR-087/S3}
- **WHEN** a release that does not declare `:in_app` notifies a member
- **THEN** no inbox entry is written and the notification goes by the person's other channels

### Requirement: `accounts/FR-088` - a person reads and marks only their own inbox

A person SHALL read their inbox for the organization they are bound to, newest
first and a page at a time, and SHALL read its unread count. They SHALL mark
one entry read, or every entry read at once. Nobody SHALL read, count or mark
another person's entries, a member of the same organization included, and an
entry of one organization SHALL NOT appear while the person is bound to
another.

#### Scenario: marking all read clears the count {#accounts/FR-088/S1}
- **GIVEN** a member with three unread entries in organization O
- **WHEN** they mark all read
- **THEN** the unread count in O is zero and the three entries read as read

#### Scenario: another person's entry is out of reach {#accounts/FR-088/S2}
- **GIVEN** member A with an entry in O, and member B of O
- **WHEN** B lists the inbox, reads the count and marks A's entry read by its id
- **THEN** B sees no entry of A, the count excludes it, and the mark is refused

#### Scenario: another organization's entries stay there {#accounts/FR-088/S3}
- **GIVEN** a person with an entry in O1, now bound to O2
- **WHEN** they list their inbox
- **THEN** the entry of O1 is not listed

### Requirement: `accounts/FR-089` - open pages hear of a committed entry and the new count

After an inbox entry is written or marked, and only once that write has
committed, the platform SHALL broadcast the entry and the person's new unread
count in that organization on one topic for that person and organization. A
write that rolls back SHALL broadcast nothing.

#### Scenario: a new entry reaches an open page {#accounts/FR-089/S1}
- **GIVEN** a subscriber to the topic of member M in organization O
- **WHEN** M is notified in-app in O
- **THEN** the subscriber receives the entry and an unread count one higher, after the entry is readable

#### Scenario: a rolled-back write is silent {#accounts/FR-089/S2}
- **WHEN** an entry is written inside a transaction that then rolls back
- **THEN** the subscriber receives nothing and no entry exists

### Requirement: `accounts/FR-090` - a recipient who cannot read the subject is told on no channel

When a subject's sender answers which of the recipients may read what the
notification is about, the platform SHALL tell only those, on every channel,
asking once for all recipients of one notification. A sender that gives no
answer SHALL leave the recipients as preferences and memberships select them
(`accounts/FR-041`). An answer that fails SHALL tell nobody and SHALL log the
subject and the failure.

#### Scenario: a recipient without access is left out {#accounts/FR-090/S1}
- **GIVEN** two members who enabled subject `deal_won` on email and in-app, and a sender whose readability answer includes only the first
- **WHEN** a `deal_won` notification is sent
- **THEN** the first member gets the mail and the entry, the second gets neither, and the answer was asked once

#### Scenario: a failing answer tells nobody {#accounts/FR-090/S2}
- **WHEN** the sender's readability answer raises
- **THEN** no channel is used, and one log line names the subject and the failure

### Requirement: `accounts/FR-091` - a product notifies by declaration, through one public interface

A product SHALL be able to deliver a notification on every declared channel
by declaring the subject, the channel and an effect, and writing only a
sender that renders the notification for one recipient. The platform SHALL
choose the recipients, apply the readability answer, render in each
recipient's language, and deliver on each of their channels, for a product
that names none of these steps. The notification SHALL be recorded in the
transaction of the action that causes it, and SHALL NOT be delivered if that
transaction rolls back (`platform/FR-021`). A sender written before this
interface, which builds and sends its own mail, SHALL keep working unchanged.

#### Scenario: a fixture product notifies with a declaration and a renderer {#accounts/FR-091/S1}
- **GIVEN** a fixture product that declares subject `report_failed` with a sender implementing only the render callback, the `:in_app` channel, and an effect on its resource's `fail` action
- **WHEN** the `fail` action runs for a report in organization O with one subscribed member
- **THEN** that member gets the rendered mail and an inbox entry, in their language, with no worker or recipient code in the fixture

#### Scenario: a rolled-back action notifies nobody {#accounts/FR-091/S2}
- **WHEN** the `fail` action of S1 runs in a transaction that rolls back
- **THEN** no mail is sent and no entry is written

#### Scenario: an older sender is unchanged {#accounts/FR-091/S3}
- **WHEN** the platform's `member_joined` notification is sent through its existing sender
- **THEN** recipients and mail content equal those before this change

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

### Requirement: `accounts/FR-069` - the judge sees the person and the product is told when a password is set

When a product's authority exports `judge_password/3`, the platform SHALL ask it with the person (or `nil` before the account exists), the new password and the organization, in preference to `judge_password/2`. When the authority exports `password_set/2`, the platform SHALL ask it once per registration, change or reset that sets a password, inside the same transaction and after the new hash is written; any answer but `:ok`, a raise included, SHALL roll the write back and leave the earlier password in force.

#### Scenario: a reused password is refused {#accounts/FR-069/S1}
- **GIVEN** organization O whose authority records each hash from `password_set/2` and refuses any of a person's last three passwords, and member P who set passwords A, B and C in that order
- **WHEN** P changes the password from C to A
- **THEN** the change is refused with the authority's message on the password field and C still signs P in

#### Scenario: a failed notice rolls the reset back {#accounts/FR-069/S2}
- **GIVEN** member P with password A and an authority whose `password_set/2` answers `{:error, :unavailable}`
- **WHEN** P resets the password to B with a valid reset token
- **THEN** the reset fails, A still signs P in and B does not

#### Scenario: an authority with only the two-argument judge {#accounts/FR-069/S3}
- **GIVEN** an authority that exports `judge_password/2` and neither new callback
- **WHEN** member P changes the password
- **THEN** `judge_password/2` is asked with the password and each of P's organizations, as before this change

### Requirement: `accounts/FR-070` - a password sign-in is judged

On a sign-in with a password, the platform SHALL judge the entered password for each organization the person belongs to. An explicit refusal SHALL hold that organization's binding as a required password change until the person sets a new password, and a successful password set SHALL clear every hold of that person. A raise or a malformed answer at sign-in SHALL be logged and SHALL hold nothing. A sign-in without a password SHALL judge nothing.

#### Scenario: a rule tightened after the password was set {#accounts/FR-070/S1}
- **GIVEN** member P of organizations O and Q with a 10-character password, and O's authority now refusing passwords shorter than 12
- **WHEN** P signs in with the password and binds O
- **THEN** P is sent to set a new password, and after P sets a 14-character password P binds O and Q with no hold

#### Scenario: a passkey sign-in {#accounts/FR-070/S2}
- **GIVEN** the same P and rule, with no hold recorded
- **WHEN** P signs in with a passkey and binds O
- **THEN** P is bound to O and no judge was asked

#### Scenario: a broken judge holds nothing {#accounts/FR-070/S3}
- **GIVEN** member P of O, whose judge raises
- **WHEN** P signs in with the password and binds O
- **THEN** P is bound to O and the raise is logged with the organization

### Requirement: `accounts/FR-071` - registration from an invitation is judged by the inviting organization

A registration that names a pending invitation to the same address SHALL have its password judged by the inviting organization before the account is created; a refusal SHALL create no account and leave the invitation pending. A registration that names no invitation, or one that is not pending for that address, SHALL be judged by no organization.

#### Scenario: a refused password from an invitation link {#accounts/FR-071/S1}
- **GIVEN** organization O, whose authority refuses passwords shorter than 12, with a pending invitation to x@example.com
- **WHEN** x@example.com registers from the invitation link with a 9-character password
- **THEN** registration is refused with O's message on the password field, no account exists for the address and the invitation is still pending

#### Scenario: a registration with no invitation {#accounts/FR-071/S2}
- **GIVEN** the same O and invitation
- **WHEN** x@example.com registers from the sign-in page, naming no invitation, with a 9-character password
- **THEN** the account is created and no judge was asked

### Requirement: `accounts/FR-072` - a session records its client and its start and end carry it

A bound session SHALL record the client address and the user agent it bound from, and an organization's live session list SHALL show them. The binding's start and end events SHALL carry the bound session's row id as `session_id`, and a start SHALL be emitted for every binding to an organization, the organization a switch enters included. No token or token identifier SHALL be emitted.

#### Scenario: an owner sees where a session came from {#accounts/FR-072/S1}
- **GIVEN** member M of organization O whose browser at 203.0.113.7 sends the user agent "Firefox/140" through the trusted proxy
- **WHEN** M binds O and the owner of O lists O's live sessions
- **THEN** M's session shows 203.0.113.7 and "Firefox/140"

#### Scenario: a journal pairs a start with its end {#accounts/FR-072/S2}
- **GIVEN** a handler on the binding events and member M bound to O on two devices
- **WHEN** M signs out on the second device
- **THEN** the handler saw two starts with different `session_id` values and one end whose `session_id` is the second start's, with the reason `:sign_out` and no token in any event

#### Scenario: a switch starts a session in the organization entered {#accounts/FR-072/S3}
- **GIVEN** a handler on the binding events and member M of O and Q, bound to O
- **WHEN** M switches to Q
- **THEN** the handler saw an end in O with the reason `:switch` and a start in Q with a new `session_id`

### Requirement: `accounts/FR-073` - a withdrawal ends the member's sessions in that organization

Withdrawing a membership SHALL end every session of that person bound to that organization at once: it leaves the organization's live session list, its open pages leave, and an end with the reason `:membership_withdrawn` is emitted for each. Sessions bound to other organizations SHALL be untouched, and the person SHALL NOT be signed out.

#### Scenario: a dismissed member's open pages {#accounts/FR-073/S1}
- **GIVEN** member M bound to organization O on two devices, one with a live page open
- **WHEN** the owner of O withdraws M's membership
- **THEN** the live page leaves at once, O's live session list no longer shows M, and two ends with the reason `:membership_withdrawn` are emitted

#### Scenario: another organization's session {#accounts/FR-073/S2}
- **GIVEN** member M bound to O on one device and to organization Q on another
- **WHEN** the owner of O withdraws M's membership in O
- **THEN** M's session in Q still serves requests, and M's device that was bound to O can bind Q without signing in again

### Requirement: `accounts/FR-074` - a product ends the sessions it no longer admits, and idle sessions are not listed

A product SHALL be able to end, in one call, every session bound to an organization whose next request its authority would refuse; each is ended with the reason `:refused_by_product`, and a session the authority holds for a password change SHALL be left open. An organization's live session list SHALL leave out sessions past the organization's idle limit.

#### Scenario: a changed rule reaches open sessions {#accounts/FR-074/S1}
- **GIVEN** members M, N and P bound to organization O, and O's authority now answering `{:refuse, "access closed"}` for M, `:change_password` for N and `:admit` for P
- **WHEN** the product ends O's refused sessions
- **THEN** M's session is ended with the reason `:refused_by_product`, and N's and P's sessions are still open

#### Scenario: an idle session is not listed {#accounts/FR-074/S2}
- **GIVEN** organization O with an idle limit of 15 minutes, and member M whose last request was 20 minutes ago
- **WHEN** the owner of O lists O's live sessions
- **THEN** M's session is not in the list

### Requirement: `accounts/FR-067` - an open page leaves at the idle deadline

A live page of a session bound to an organization with an idle limit SHALL end the session and leave for sign-in when the deadline passes with no request from the person, without waiting for a request or an event. The person SHALL return to that page after signing in.

#### Scenario: a page left open on a shared screen {#accounts/FR-067/S1}
- **GIVEN** organization O with an idle limit of 15 minutes, and member M's live page of O, connected, sending only heartbeats
- **WHEN** 16 minutes pass on the session clock and M sends nothing
- **THEN** the page leaves for sign-in with the page remembered, M's session token is revoked, and no request from M was needed

#### Scenario: an event moves the deadline {#accounts/FR-067/S2}
- **GIVEN** the same page
- **WHEN** M sends an event at minute 10 and nothing after it
- **THEN** the page is still open at minute 16 and leaves at minute 25

### Requirement: `accounts/FR-068` - only the person changes their own password

`:change_password` SHALL succeed only when the actor is the person whose password it changes. Any other actor, including another member, an organization's manager and an API token, SHALL be refused and the password SHALL stay as it was.

#### Scenario: the person changes it {#accounts/FR-068/S1}
- **GIVEN** person P signed in, with the current password
- **WHEN** P runs `:change_password` as actor for P with the current and a new password
- **THEN** the new password is set

#### Scenario: someone else tries {#accounts/FR-068/S2}
- **GIVEN** person Q, a manager of P's organization, holding P's current password
- **WHEN** Q runs `:change_password` on P as actor Q
- **THEN** the call is refused as forbidden and P's password is unchanged

### Requirement: `accounts/FR-085` - the relay adapter's answers are the platform's delivery verdicts

`Lagrange.Mailer.Relay` SHALL send through the SMTP relay its config
names, with a login, and SHALL answer as the platform's other mail
adapter does: a message the relay accepted for every recipient is
sent; a permanent refusal (a 5xx reply to the sender, a recipient or
the data) SHALL be a refusal carrying the reply code and text, so that
it is not retried (`accounts/FR-009`); a temporary refusal (a 4xx
reply), a refused or dropped connection and a timeout SHALL be
unreachable, so that the message stays due and is retried. The login's
password SHALL appear in no log line, error or verdict. A production
boot configured for the relay adapter with no password SHALL stop,
naming the variable; another environment SHALL log the same message
and continue.

#### Scenario: the relay accepts {#accounts/FR-085/S1}
- **GIVEN** a relay stub that accepts the login, the sender and the recipient
- **WHEN** an identity message is delivered through the adapter
- **THEN** the adapter answers sent, and the stub received the message once with the configured login

#### Scenario: the relay refuses for good {#accounts/FR-085/S2}
- **GIVEN** a relay stub that answers `550 5.1.1` to the recipient
- **WHEN** the message is delivered
- **THEN** the adapter answers refused with `550` and the reply text, the job is not retried, and no log line holds the password

#### Scenario: the relay is away or busy {#accounts/FR-085/S3}
- **GIVEN** a relay stub that answers `451 4.3.0` to the data, and then no stub listening
- **WHEN** the message is delivered each time
- **THEN** the adapter answers unreachable both times, and the message stays due

#### Scenario: production without the password {#accounts/FR-085/S4}
- **GIVEN** a production release configured for `Lagrange.Mailer.Relay` with no `LAGRANGE_MAIL_RELAY_PASSWORD`
- **WHEN** it boots
- **THEN** the boot stops naming `LAGRANGE_MAIL_RELAY_PASSWORD`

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
unexpired confirmation link, and that was registered more than 30 days ago,
SHALL be removed by a scheduled job. The address SHALL then be free to
register again. Confirmed accounts and accounts with a membership SHALL never
be removed by it.

#### Scenario: an abandoned registration is removed {#accounts/FR-084/S1}
- **GIVEN** an account registered 31 days ago, never confirmed, with no membership and its only link expired
- **WHEN** the job runs
- **THEN** the account is gone and its address can register again

#### Scenario: a confirmed or recent account stays {#accounts/FR-084/S2}
- **GIVEN** a confirmed account registered a year ago, and an unconfirmed one registered an hour ago
- **WHEN** the job runs
- **THEN** both accounts remain

### Requirement: `accounts/FR-103` - the Ecto store's migration compiles only beside its runner

`VisitorSignIn.Store.Ecto.Migration` SHALL be defined only when `Ecto.Migration.Runner` loads, so a compile where another dependency loaded `Ecto.Migration` but `ecto_sql` is off the package's code path leaves it out and prints no undefined-function warning.

#### Scenario: Ecto.Migration loaded without its runner {#accounts/FR-103/S1}
- **GIVEN** a VM with `Ecto.Migration` loaded and no `Ecto.Migration.Runner` on its code path
- **WHEN** `lib/visitor_sign_in/store/ecto.ex` compiles
- **THEN** no "is undefined" warning is printed and `VisitorSignIn.Store.Ecto.Migration` is not defined

## Declared contract

The declared contract is in [`contract.md`](contract.md), generated by `mix openspec.ash.sync` from the Ash DSL.
