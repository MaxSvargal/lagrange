# accounts Specification

## Purpose
Who a person is, which organizations they belong to, and how they come to
belong — identity, membership, invitation, and the append-only record of what
happened to an account. The structure lives in `Axonn.Accounts` and is derived
by `mix openspec.ash.sync`; this prose carries only what the DSL cannot say.

## Requirements

<!-- Deliberately empty. This capability was seeded by
     `seed-every-capability-spec` so that `mix openspec.ash.sync --check`
     grades it, not because a requirement was waiting to be written. Prose here
     carries only what the DSL cannot express; anything restating a declared
     attribute, constraint, identity, action, policy or state is a defect under
     Principle III rather than coverage. Requirements arrive with the changes
     that need them. -->

### Requirement: `accounts/FR-001` — a member sees their organization's members, and admitting them to that does not admit them to anything else

A member of an organization SHALL be able to read the grants referencing that
organization. Someone who is not a member SHALL learn nothing from the same
request — not the organization's size, not whether it exists, and not whether
any particular person belongs to it.

Admitting members to this question MUST NOT admit anyone to any other read of
the same records. Every read that is authorized today MUST remain authorized to
exactly the actors it is authorized to today.

⚠️ **This is a widening, and the narrow version already had a reason.**
`Axonn.Accounts.Membership`'s moduledoc records that its read policy is what
stops `read :for_tenant` — which exists for offboarding, not for people —
becoming a member roster, and that no create or destroy policy was written
because "writing a permissive policy now, ahead of the action it is meant to
authorize, would be guessing at a check nothing performs". The check now exists.
The widening is therefore scoped to the question that needed it and to nothing
else, which is what the second scenario asserts.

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
the grant itself. `017/FR-017` is the standing requirement; what is new is that
a person rather than the offboarding path is now performing the act.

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

Today an invitation is readable only by the address it names or the member who
issued it. That is correct for the acceptance path and insufficient for a
roster: an invitation issued by a member who has since left is otherwise visible
to nobody.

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

⚠️ **This requirement is the accepted half of a trade**, recorded in SCR-001 and
decided by the owner rather than by the implementer. `accounts/FR-001` gives a
member the organization's grants; a grant carries a `user_id` and nothing else a
person recognises, and `Axonn.Accounts.User`'s read policy admits an account to
itself alone — so the roster it authorises cannot say who is on it. Closing that
gap means a member can read a fellow member's email address. The narrower
alternatives were considered and rejected in the SCR: an anonymous roster cannot
answer "did I already invite this person", and reconstructing identities from
the invitation trail discloses the same address by a longer route while missing
every member who did not arrive by invitation.

`Axonn.Accounts.User` is the resource authentication itself reads. Admitting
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
workspace when it is bound to one. This change adds a case; it removes none.

⚠️ **The refusals below the front door are unchanged and are not this
address's to pre-empt.** A session naming an organization it no longer belongs
to is still refused where it is refused now. The front door decides which door
to knock on, not whether it opens.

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
project exists. Asking it of someone who has just signed up puts a naming
decision ahead of the thing they came to do. The name is changed later in the
organization's settings (`studio/FR-026`).

**One exception: an account with a pending domain-join offer.** If an
organization admits the account's email domain (`accounts/FR-013`), the
organizations surface MUST still be presented. It shows the offer beside the
choice to create one, and nothing is created automatically. Creating a
Default organization there would hide the person's colleagues' organization
behind an empty one of their own.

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
  membership and no pending domain-join offer
- **THEN** an organization named Default is created, the session is bound to
  it, and the session reaches the workspace without being shown the
  organization-creation form

#### Scenario: an account with a domain-join offer is asked {#accounts/FR-016/S4}
- **WHEN** a session arrives signed-in for an account with no membership whose
  email domain an organization admits
- **THEN** no organization is created
- **AND** the organizations surface shows the offer to join

#### Scenario: two arrivals found one organization {#accounts/FR-016/S5}
- **WHEN** two requests from the same account with no membership arrive
  concurrently
- **THEN** exactly one organization is created for that account, and both
  sessions are bound to it

### Requirement: `accounts/FR-011` — a person decides for themselves what they are told about, and silence is the answer until they do

A member of an organization SHALL be able to record, for each subject the
platform can notify about, whether they want to be told. The record belongs to
the person who holds it: nobody SHALL read another person's records and nobody
SHALL write them, including another member of the same organization and
including the member who granted them their membership. `accounts/FR-005` widened
one question and asserted that it widened no other; this requirement is not that
widening's second half.

**Absence MUST mean silence.** A person who holds no record for a subject MUST
NOT be mailed about it. A platform that mails somebody because a row has not yet
been written has taken a decision nobody took, and the person it mailed has no
control to point at when they ask why. This is stated as a requirement rather
than left to a declared default because it is a claim about the *read*, not
about the write: the three notifying paths MUST treat a missing record and a
record that is off as the same answer, and neither may fall back to a platform
default, an organization default, or the preference of whoever created the
project.

The subjects a person may express a preference about MUST be exactly those the
platform holds an event for. A subject with no event behind it is a switch that
cannot fire, and offering one is worse than the marked control it would replace:
a marked control says it is not connected.

A preference MUST be one record per person, per organization, per subject, per
project — and MUST remain one when the subject is not about a project and no
project is named. ⚠️ This is called out because the obvious declaration does not
hold it: a uniqueness rule over a nullable column admits unlimited rows whose
null makes each pair distinct, so a person could accumulate one duplicate record
per act of setting exactly the subject that has no project. The observable rule
is what this requirement fixes; the declaration that delivers it is the
implementer's problem.

A preference MUST NOT carry a foreign key to the project it names.
`Axonn.Hosting.Project` records why an owner is referenced by value rather than
by key, and the same reasoning governs here in the other direction: the
reference is a value this domain stores, not an edge this domain takes on.

#### Scenario: nothing asked for, nothing sent {#accounts/FR-011/S1}
- **WHEN** an event occurs for a subject a person holds no record for
- **THEN** that person is mailed nothing
- **AND** this holds for every subject the platform can notify about, asserted
  over the whole set rather than one member of it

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
`Axonn.Accounts.IdentityUrl` already applies to the host these emails link to,
for the same reason: the two are halves of one identity, and a deployment that
could configure the link but not the sender would mail working links from a
domain it does not own.

⚠️ **A sending identity is not decoration.** Receiving mail servers judge the
`From` domain against its published SPF, DKIM and DMARC records, and a message
claiming a domain whose records do not authorize the sender is the definition of
the thing spam filters exist to reject. So an unconfigured sending identity is a
misconfiguration to be refused, not a default to be guessed — there is no address
this platform may silently claim.

The three senders exist because the copy differs, not because the identity does.
Nothing in this requirement gives a sender its own address; a future one that
needs to be answerable — a support address a reply should reach — states that as
its own requirement rather than by hardcoding a second literal.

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

This restates in the specification a failure the platform already suffered and
recorded. `config/runtime.exs` carries the account of it (D73, MEASURED
2026-08-22): identity mail is sent from an after-action hook that runs inside the
action's transaction, so a transport that exited rather than returning an error
rolled the transaction back, and the observable outcome of a broken mail provider
was **no account at all**, with no error the user or the platform could read.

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

⚠️ **BREAKING, and it is not a side effect of the surface work.** Registration
currently stores a session for the new account in the same act that creates it.
That makes "we sent you an email, this panel is waiting" a lie told to somebody
who is already signed in — the wait `studio/FR-211` describes would have no end
because the visit was admitted before it began. The gate is what makes the
waiting state a real state.

⚠️ **Why this is prose rather than a contract line.** The gate is an option on
the password strategy. The contract's vocabulary reaches attributes, actions
and action arguments; it has no key for a strategy, and `mix
openspec.ash.verify` refuses a key it cannot grade rather than accepting one it
would grade as nothing. So the claim is stated here and graded by scenario. It
is a residue of introspection, not a restatement of it.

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
created, or any part of a credential. The tab that receives it is, by
construction, a tab this request cannot authenticate: it was waiting before
anyone was admitted. Anything in the payload is available to whoever is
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
deliberate, temporary decision taken by the operator on 2026-09-16, recorded
here so the next reader finds it stated rather than inferred: the platform has
no mail service it can rely on yet, and an account nobody can confirm is an
account nobody can use.

⚠️ **On, this flag removes the proof that the person holds the address.**
`accounts/FR-017` gates sign-in behind a confirmed address. The proof behind
that gate is possession of the mailbox — only somebody reading that inbox has
the link. Handing the link to whoever submitted the form replaces that proof
with "completed a second step in the same browser", which anybody can do for
any address, including an address belonging to someone else. Anything the
platform decides from a confirmed address inherits that weakening; a
membership granted by matching an address domain would be grantable by anybody
who can type that domain. This is the cost of the default above, and it is
recorded rather than mitigated because it is the operator's decision, to be
reversed by hand.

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

### Requirement: `accounts/FR-013` — an organization's claim on an email domain admits nobody until the platform has proved control of it, and a member may claim only the domain of their own address

An organization MAY claim an email domain. The claim MUST NOT admit anybody
until the platform has observed evidence that somebody controlling that
domain's DNS arranged it *for this claim*, and MUST NOT admit anybody then
either unless the organization has separately decided to admit people.

**Proving control and admitting people are two decisions and MUST be recorded
apart.** The platform MUST NOT treat the proof as the decision. A single stored
fact for both would mean that publishing a DNS record opened an organization's
door, and nobody would have decided to open it — the record was published to
answer a challenge, which is not the same act as admitting colleagues. The
reverse ordering MUST also hold: a claim the organization has decided to admit
people through, but which is unproven, admits nobody.

**The evidence MUST be specific to the claim.** A record carrying some other
claim's token, or a record placed for some other purpose by the same
organization, MUST NOT verify a claim. This is the rule the platform already
holds for hostnames — evidence offered for one registration does not verify
another — and it is what makes the proof mean "the person who arranged this
knew this claim's secret" rather than "somebody once put a record in this
zone".

**The label the platform reads MUST be distinct from the one it reads for
hostname verification.** The two proofs have different subjects and different
consequences: one authorizes a publicly-trusted certificate, the other admits
people into an organization. A zone whose records cannot be told apart is a
zone whose owner cannot revoke one without guessing about the other.

**A member MAY claim only the domain their own confirmed address is at.**
⚠️ This is the constraint that makes the feature safe to give to every member,
and it exists because `studio/FR-026` establishes that there is no role: every
member of an organization sees the same controls, so the claim control is
reachable by all of them. Without this constraint a member who controls any
domain at all could verify it and admit people of their own choosing into an
organization they merely belong to. With it, the widest available act is
admitting other people who already hold an address at the domain the acting
member's own address is at.

The refusal MUST name the domain rather than accept the claim and ignore it. A
claim that is stored but can never verify is a row that will be waited on.

**A claim that is never proved MUST NOT hold its domain indefinitely.** After a
bounded window the platform MUST remove it, and the domain MUST be immediately
claimable again — by the same organization or by another. A verified claim MUST
NOT be disturbed by that removal.

**An observation that fails and an observation that could not be made MUST have
the same effect: nothing.** A resolver error MUST leave every claim exactly as
it was. No branch may exist that turns a broken resolver into a proof, because
the cheap direction is a claim that verifies a minute later and the expensive
one is an organization admitting people on evidence nobody produced.

Whether the platform re-checks a verified claim is settled here as **no**: the
organization revokes a claim by removing it. A sweep that re-read DNS would let
a flapping resolver open and close an organization's door with nobody deciding
anything, which is a worse failure than a stale claim the organization can see
and remove.

#### Scenario: a fresh claim admits nobody {#accounts/FR-013/S1}
- **WHEN** a member claims their own email domain
- **THEN** the claim is unproven and admits nobody
- **AND** the secret it carries is not the secret any other claim carries

#### Scenario: the claim's own evidence proves it {#accounts/FR-013/S2}
- **WHEN** the claim's own secret is published where the platform reads for it
- **THEN** the claim records that control was proved, and when
- **AND** no decision to admit anybody has been taken by that proof

#### Scenario: somebody else's evidence proves nothing {#accounts/FR-013/S3}
- **WHEN** the published record carries a different claim's secret, or sits at
  the label the platform reads for hostname verification instead
- **THEN** the claim stays unproven

#### Scenario: a domain that is not the member's own {#accounts/FR-013/S4}
- **WHEN** a member claims a domain their own confirmed address is not at
- **THEN** the claim is refused
- **AND** the refusal names the domain

#### Scenario: an unproven claim does not hold its domain {#accounts/FR-013/S5}
- **WHEN** the window for proving a claim passes without a proof
- **THEN** the claim is removed and its domain can be claimed again at once
- **AND** a claim that was proved is left alone

#### Scenario: a resolver that cannot answer {#accounts/FR-013/S6}
- **WHEN** the platform's attempts to observe evidence fail, repeatedly
- **THEN** every claim is exactly as it was
- **AND** none of them has been proved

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

The set of languages MUST be closed. A request for a language the product does
not have MUST resolve to one it does, rather than producing a screen where some
sentences are translated and the rest are not.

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
- a grant naming it for any other user;
- an email-domain claim by it;
- a domain join into it.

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

The right password for an address that has not been confirmed MUST NOT end at
a refusal. A fresh confirmation link MUST be mailed to that address, and the
surface MUST wait for it as it does after registering (`studio/FR-211`). Only
the owner of the password can cause that mail.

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
- **THEN** no session is started, a new confirmation link is mailed to the
  address, and the surface waits for that address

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

Why: the provider's daily-limit answer was classified as a refusal, so the job was cancelled and the message lost; the five quick attempts of a retry end in minutes, so even a retry could not outlast a daily limit. The person who asked for a reset was then told to try again in a few minutes, and a retry in a few minutes meets the same limit.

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
(`studio/FR-211`). Five attempts over about ninety seconds gave up before the
outage ended and left that person with an account they could not confirm.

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

Why: the operator's page keeps the invitation as it read it, and a resend validated against that copy replaced the invitation a second time and left the first replacement valid. Two links worked and the operator could not tell which one the invitee held.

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

This is the case of the requirement that an identity form says what it refused (`accounts/FR-025`) in which two sentences were said and one was false.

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

## Declared contract

Generated from the Ash DSL. Never hand-edited — change the resource and run
`mix openspec.ash.sync`.

<!-- ash-derived:start domain=Axonn.Accounts -->

_Generated by `mix openspec.ash.sync` from the Ash DSL. Do not edit._

**Domain:** `Axonn.Accounts`

### `Axonn.Accounts.ApiIdempotencyKey`

**Multitenancy:** `:attribute`, attribute `:tenant_id`.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `body` | `Binary` | yes | yes | -- |
| `expires_at` | `UtcDatetimeUsec` | no | yes | -- |
| `fingerprint` | `Binary` | no | yes | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `key` | `String` | no | yes | -- |
| `status` | `Integer` | yes | yes | -- |
| `tenant_id` | `UUID` | no | yes | -- |
| `token_id` | `UUID` | no | yes | -- |

#### Identities

- `unique_token_key`: `token_id`, `key`

#### Actions

- **`prune_expired`** (`action`) -- **escape hatch:** generic (`Axonn.Resource.Actions.Prune`)
  - Runs `:prune` in every tenant; the `:prune` schedule calls it.
- **`claim`** (`create`)
  - Claims `key` for the token; a second claim of the same key fails on the identity.
  - change set_attribute(attribute: `:expires_at`, value: _opaque (function)_)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`prune`** (`destroy`)
  - Removes the keys past their lifetime, in every tenant.
  - change filter(filter: `expires_at <= now()`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`release`** (`destroy`)
  - Frees the key after a request that failed on the platform's side.
  - change `Axonn.Resource.Changes.ReportTenant`
- **`by_key`** (`read`)
  - The live claim of `key` by the token.
  - arg `key`: `String`, nullable no
  - arg `token_id`: `UUID`, nullable no
  - filter `(token_id == {:_arg, :token_id}) and (key == {:_arg, :key}) and (expires_at > now())`
- **`read`** (`read`, primary)
  - The tenant's idempotency keys.
- **`settle`** (`update`)
  - Records the answer the claimed request got.
  - change `Axonn.Resource.Changes.ReportTenant`

#### Policies

```
When:
  AshOban is performing this interaction
Then:
  authorize_if: action == :prune_expired
  
When:
  action == :prune
Then:
  forbid_if: always true
  
When:
  action.type in [:create, :read, :update, :destroy]
Then:
  authorize_if: tenant_id == {:_context, :tenant_id}
```

### `Axonn.Accounts.ApiToken`

**Multitenancy:** `:attribute`, attribute `:tenant_id`.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `expires_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `last_used_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `name` | `String` | no | yes | -- |
| `prefix` | `String` | no | yes | -- |
| `revoked_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `scopes` | `{:array, Ash.Type.String}` | no | yes | `[]` |
| `secret_hash` | `Binary` | no | no | -- |
| `tenant_id` | `UUID` | no | yes | -- |
| `user_id` | `UUID` | no | yes | -- |

#### Identities

- `unique_secret_hash`: `secret_hash`

#### Relationships

- `user` (`belongs_to`) -> `Axonn.Accounts.User`

#### Actions

- **`authenticate`** (`action`) -- **escape hatch:** generic (`Ash.Resource.Action.ImplementationFunction`)
  - The live token a presented secret names: not revoked, not expired. Records `last_used_at` at most once a minute. 
  - arg `secret`: `String`, nullable no
- **`issue`** (`create`)
  - Issues a token for the scope's tenant, held by the acting member. The secret is in `__metadata__.secret` of the result and nowhere else. 
  - change relate_actor(allow_nil?: `false`, relationship: `:user`)
  - change `Axonn.Accounts.ApiToken.Changes.GenerateSecret`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`by_secret_hash`** (`read`)
  - The token with this secret hash, in any tenant. Read by `:authenticate` only.
  - arg `secret_hash`: `Binary`, nullable no
  - filter `secret_hash == {:_arg, :secret_hash}`
- **`mine`** (`read`)
  - The tenant's API tokens, newest first; never a secret.
  - prepare build(options: `[sort: [inserted_at: :desc]]`)
- **`read`** (`read`, primary)
  - API tokens, filtered by the read policy to the scope's tenant.
- **`revoke`** (`update`)
  - Revokes the token; it never authenticates again.
  - change set_attribute(attribute: `:revoked_at`, value: _opaque (function)_)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`touch`** (`update`)
  - Records that the token was just used.
  - change set_attribute(attribute: `:last_used_at`, value: _opaque (function)_)
  - change `Axonn.Resource.Changes.ReportTenant`

#### Policies

```
When:
  action == :authenticate
Then:
  authorize_if: always true
  
When:
  action == :by_secret_hash
Then:
  forbid_if: always true
  
When:
  action == :touch
Then:
  forbid_if: always true
  
When:
  action == :issue
Then:
  authorize_if: actor is a member of the scope's tenant
  
When:
  action.type == :read
Then:
  authorize_if: tenant_id == {:_context, :tenant_id}
  
When:
  action == :revoke
Then:
  forbid_unless: actor is a member of the scope's tenant
  authorize_if: tenant_id == {:_context, :tenant_id}
```

### `Axonn.Accounts.EmailDomainClaim`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `claimed_by_id` | `UUID` | no | yes | -- |
| `domain` | `CiString` | no | yes | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `joining_enabled` | `Boolean` | no | yes | `false` |
| `tenant_id` | `UUID` | no | yes | -- |
| `verification_token` | `String` | no | yes | -- |
| `verified_at` | `UtcDatetimeUsec` | yes | yes | -- |

#### Identities

- `unique_claim`: `tenant_id`, `domain`

#### Relationships

- `claimed_by` (`belongs_to`) -> `Axonn.Accounts.User`

#### Actions

- **`claim`** (`create`)
  - Claims an email domain for an organization. The domain must be the tail of the acting member's own confirmed address. The claim starts unverified, with joining off and a fresh token to publish. 
  - change `Axonn.Accounts.EmailDomainClaim.Changes.NormalizeJoinDomain`
  - change `Axonn.Accounts.EmailDomainClaim.Changes.SetClaimant`
  - change `Axonn.Accounts.EmailDomainClaim.Changes.MintJoinToken`
  - validate `Axonn.Accounts.EmailDomainClaim.Validations.OwnConfirmedDomain`
  - validate `Axonn.Accounts.Validations.HouseAdmitsOperatorAccounts`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`release`** (`destroy`)
  - Removes a claim. Nobody is admitted through it afterwards; the members it admitted stay members. 
  - change `Axonn.Resource.Changes.ReportTenant`
- **`for_tenant`** (`read`)
  - One organization's claims, by domain, with each one's token and state.
  - arg `tenant_id`: `UUID`, nullable no
  - filter `tenant_id == {:_arg, :tenant_id}`
  - prepare build(options: `[sort: [domain: :asc]]`)
- **`joinable_for_domain`** (`read`)
  - The claims on one domain that are both verified and joining-enabled: the organizations a person holding a confirmed address there may be offered. 
  - arg `domain`: `CiString`, nullable no
  - filter `(domain == {:_arg, :domain}) and not is_nil(verified_at) and (joining_enabled == true)`
- **`read`** (`read`, primary)
  - Every claim. Platform-side only; a member reads `for_tenant`.
- **`unverified_before`** (`read`)
  - Claims still unproven that were made before `cutoff`. Read by both sweeps: with a cutoff of now it is every pending claim, with a cutoff of now minus the window it is every expired one. 
  - arg `cutoff`: `UtcDatetimeUsec`, nullable no
  - filter `is_nil(verified_at) and (inserted_at < {:_arg, :cutoff})`
  - prepare build(options: `[sort: [inserted_at: :asc]]`)
- **`mark_verified`** (`update`)
  - Records that the claim's own token was found at its label. Sets `verified_at` and nothing else: it does not turn joining on. 
  - change set_attribute(attribute: `:verified_at`, value: _opaque (function)_)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`set_joining`** (`update`)
  - Turns automatic joining on or off. On an unverified claim this is stored and admits nobody until the claim is proved. 
  - arg `enabled`: `Boolean`, nullable no
  - change set_attribute(attribute: `:joining_enabled`, value: arg(enabled))
  - change `Axonn.Resource.Changes.ReportTenant`

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `Axonn.Resource.Changes.Audit`

#### Policies

```
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  actor is an enabled operator
Then:
  authorize_if: always true
  
When:
  action in [:claim, :for_tenant]
Then:
  authorize_if: actor is a member of the organization the request names
  
When:
  action in [:set_joining, :release]
Then:
  authorize_if: actor is a member of the organization this claim belongs to
  
When:
  action in [:read, :mark_verified, :unverified_before, :joinable_for_domain]
Then:
  forbid_if: always true
```

### `Axonn.Accounts.Event`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `action` | `Atom` | no | no | -- |
| `action_type` | `Atom` | no | no | -- |
| `actor_user_id` | `UUID` | yes | no | -- |
| `changed_attributes` | `Map` | no | no | `%{}` |
| `data` | `Map` | no | no | `%{}` |
| `id` | `UUIDv7` | no | no | _opaque (function)_ |
| `metadata` | `Map` | no | no | `%{}` |
| `occurred_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `record_id` | `UUID` | no | no | -- |
| `resource` | `Atom` | no | no | -- |
| `version` | `Integer` | no | no | `1` |

#### Actions

- **`replay`** (`action`) -- **escape hatch:** generic (`AshEvents.EventLog.Actions.Replay`)
  - arg `last_event_id`: `UUIDv7`, nullable yes
  - arg `point_in_time`: `UtcDatetimeUsec`, nullable yes
- **`create`** (`create`)
- **`for_tenant`** (`read`)
  - Every recorded act concerning one organization, newest first.
  - arg `tenant_id`: `UUID`, nullable no
  - filter `fragment("? ->> 'tenant_id'",  metadata) == type({:_arg, :tenant_id},  :string)`
  - prepare build(options: `[sort: [occurred_at: :desc, id: :desc]]`)
- **`read`** (`read`, primary)
  - The whole identity audit log, across every organization. The tenant-scoped view of it is `:for_tenant`; this action is reachable only through the platform-admin bypass. 

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `Axonn.Resource.Changes.Audit`

#### Policies

```
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  actor is an enabled operator
Then:
  authorize_if: always true
  
When:
  action == :for_tenant
Then:
  authorize_if: actor is a member of the organization the request names
```

### `Axonn.Accounts.GuidancePreference`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `kind` | `Atom` | no | yes | -- |
| `muted` | `Boolean` | no | yes | `false` |
| `user_id` | `UUID` | no | yes | -- |

#### Identities

- `unique_kind`: `user_id`, `kind`

#### Relationships

- `user` (`belongs_to`) -> `Axonn.Accounts.User`

#### Actions

- **`set`** (`create`)
  - Records one person's answer for one kind of guide. Setting the same kind again updates that record rather than adding one.
  - change `Axonn.Resource.Changes.ReportTenant`
- **`for_actor`** (`read`)
  - Every guidance preference the acting person holds.
  - prepare build(options: `[sort: [kind: :asc]]`)

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- validate `Axonn.Accounts.Validations.Declared`(field: `:kind`, among: `:kinds`)

#### Policies

```
When:
  action.type == :read
Then:
  authorize_if: user_id == {:_actor, :id}
  
When:
  action.type == :create
Then:
  authorize_if: relating this.user to the actor
```

### `Axonn.Accounts.Invitation`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `accepted_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `email` | `CiString` | no | yes | -- |
| `expires_at` | `UtcDatetimeUsec` | no | yes | _opaque (function)_ |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `invited_by_id` | `UUID` | yes | yes | -- |
| `superseded_by_id` | `UUID` | yes | yes | -- |
| `tenant_id` | `UUID` | no | yes | -- |

#### Relationships

- `invited_by` (`belongs_to`) -> `Axonn.Accounts.User`

#### Actions

- **`invite`** (`create`) -- **escape hatch:** manual
  - Invites an email address to one organization (FR-012).
  - change `AshEvents.Events.Changes.StoreChangesetParams`
  - change `AshEvents.Events.Changes.ApplyReplayPrimaryKey`
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Invitation.Changes.AttributeIssueToActor, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Invitation.Changes.RecordAuditSubject, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayValidationWrapper`(message: `nil`, validation: `%Ash.Resource.Validation{validation: {Axonn.Accounts.Validations.HouseAdmitsOperatorAccounts, []}, module: Axonn.Accounts.Validations.HouseAdmitsOperatorAccounts, opts: [], only_when_valid?: false, description: nil, message: nil, before_action?: false, always_atomic?: false, where: [], on: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Resource.Effects.Changes.Record, [effect: :send_invitation]}, on: nil, only_when_valid?: true, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Resource.Changes.ReportTenant, []}, on: nil, only_when_valid?: true, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Resource.Changes.RecordFunnelStep, [funnel: :collaboration, step: :invited]}, on: nil, only_when_valid?: true, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.Changes.ApplyChangedAttributes`(replay_config: `[]`)
- **`reissue`** (`create`) -- **escape hatch:** manual
  - The replacement row a resend creates (`accounts/FR-023`). Called only by `Changes.Supersede`, inside the resend's transaction; issued by the platform, so no member is recorded, and mailed by its `:send_invitation` effect. 
  - change `AshEvents.Events.Changes.StoreChangesetParams`
  - change `AshEvents.Events.Changes.ApplyReplayPrimaryKey`
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Invitation.Changes.RecordAuditSubject, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Resource.Effects.Changes.Record, [effect: :send_invitation]}, on: nil, only_when_valid?: true, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Resource.Changes.ReportTenant, []}, on: nil, only_when_valid?: true, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.Changes.ApplyChangedAttributes`(replay_config: `[]`)
- **`pending_for_email`** (`read`)
  - Unaccepted, unexpired invitations addressed to one address.
  - arg `email`: `CiString`, nullable no
  - filter `(email == {:_arg, :email}) and is_nil(accepted_at) and (expires_at > now())`
  - prepare build(options: `[sort: [inserted_at: :asc]]`)
- **`pending_for_tenant`** (`read`)
  - Unaccepted, unexpired invitations issued for one organization.
  - arg `tenant_id`: `UUID`, nullable no
  - filter `(tenant_id == {:_arg, :tenant_id}) and is_nil(accepted_at) and (expires_at > now())`
  - prepare build(options: `[sort: [inserted_at: :asc]]`)
- **`read`** (`read`, primary)
  - Invitations the actor may see: the ones addressed to their email address, and the ones they issued themselves. An organization's pending list is `:pending_for_tenant`. 
- **`accept`** (`update`) -- **escape hatch:** manual
  - Accepts an invitation, granting the actor membership (FR-013, FR-014).
  - change `AshEvents.Events.Changes.StoreChangesetParams`
  - change `AshEvents.Events.Changes.ApplyReplayPrimaryKey`
  - change `AshEvents.Events.ReplayValidationWrapper`(message: `nil`, validation: `%Ash.Resource.Validation{validation: {Axonn.Accounts.Invitation.Validations.Acceptable, []}, module: Axonn.Accounts.Invitation.Validations.Acceptable, opts: [], only_when_valid?: false, description: nil, message: nil, before_action?: false, always_atomic?: false, where: [], on: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Invitation.Changes.ArbitrateSingleUse, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Ash.Resource.Change.SetAttribute, [value: &DateTime.utc_now/0, attribute: :accepted_at]}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Invitation.Changes.RecordAuditSubject, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Invitation.Changes.GrantMembership, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Invitation.Changes.ClearJoinExclusion, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Resource.Changes.ReportTenant, []}, on: nil, only_when_valid?: true, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.Changes.ApplyChangedAttributes`(replay_config: `[]`)
- **`resend`** (`update`) -- **escape hatch:** manual
  - Replaces a pending invitation's link (`accounts/FR-023`): a new invitation for the same address and organization with a fresh expiry, this one expired now and pointed at it, and the new one mailed by its effect. Refused unless pending. An operator's act, with a reason, audited. 
  - change `AshEvents.Events.Changes.StoreChangesetParams`
  - change `AshEvents.Events.Changes.ApplyReplayPrimaryKey`
  - change `AshEvents.Events.ReplayValidationWrapper`(message: `nil`, validation: `%Ash.Resource.Validation{validation: {Axonn.Accounts.Invitation.Validations.Resendable, []}, module: Axonn.Accounts.Invitation.Validations.Resendable, opts: [], only_when_valid?: false, description: nil, message: nil, before_action?: false, always_atomic?: false, where: [], on: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Invitation.Changes.Supersede, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Invitation.Changes.RecordAuditSubject, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Resource.Changes.ReportTenant, []}, on: nil, only_when_valid?: true, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.Changes.ApplyChangedAttributes`(replay_config: `[]`)

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `Axonn.Resource.Changes.Audit`

#### Policies

```
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  actor is an enabled operator
Then:
  authorize_if: always true
  
When:
  action == :pending_for_tenant
Then:
  authorize_if: actor is a member of the organization the request names
  
When:
  action.type == :read
Then:
  authorize_if: email == {:_actor, :email}
  authorize_if: not is_nil(invited_by_id) and (invited_by_id == {:_actor, :id})
  
When:
  action == :invite
Then:
  authorize_if: actor is a member of the organization the request names
  
When:
  action == :accept
Then:
  authorize_if: email == {:_actor, :email}
```

### `Axonn.Accounts.JoinExclusion`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `excluded_at` | `UtcDatetimeUsec` | no | yes | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `tenant_id` | `UUID` | no | yes | -- |
| `user_id` | `UUID` | no | yes | -- |

#### Identities

- `unique_exclusion`: `user_id`, `tenant_id`

#### Actions

- **`record`** (`create`)
  - Remembers that a person was withdrawn from an organization. A second withdrawal refreshes the time rather than adding a row. 
  - change set_attribute(attribute: `:excluded_at`, value: _opaque (function)_)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`clear`** (`destroy`)
  - Lifts an exclusion. What accepting an invitation to the organization does.
  - change `Axonn.Resource.Changes.ReportTenant`
- **`for_user_in_tenant`** (`read`)
  - The exclusion keeping one person from being offered one organization, if any.
  - arg `tenant_id`: `UUID`, nullable no
  - arg `user_id`: `UUID`, nullable no
  - filter `(user_id == {:_arg, :user_id}) and (tenant_id == {:_arg, :tenant_id})`
- **`read`** (`read`, primary)
  - Every exclusion. Platform-side only.

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `Axonn.Resource.Changes.Audit`

#### Policies

```
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  actor is an enabled operator
Then:
  authorize_if: always true
  
When:
  always true
Then:
  forbid_if: always true
```

### `Axonn.Accounts.Membership`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `granted_at` | `UtcDatetimeUsec` | no | yes | _opaque (function)_ |
| `granted_by_id` | `UUID` | yes | yes | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `tenant_id` | `UUID` | no | yes | -- |
| `user_id` | `UUID` | no | yes | -- |

#### Identities

- `unique_user_tenant`: `user_id`, `tenant_id`

#### Relationships

- `granted_by` (`belongs_to`) -> `Axonn.Accounts.User`
- `tenant` (`has_one`) -> `Axonn.Tenancy.Tenant`
- `user` (`belongs_to`) -> `Axonn.Accounts.User`

#### Actions

- **`grant`** (`create`) -- **escape hatch:** manual
  - Grants a user membership in an organization.
  - change `AshEvents.Events.Changes.StoreChangesetParams`
  - change `AshEvents.Events.Changes.ApplyReplayPrimaryKey`
  - change `AshEvents.Events.ReplayValidationWrapper`(message: `nil`, validation: `%Ash.Resource.Validation{validation: {Axonn.Accounts.Validations.HouseAdmitsOperatorAccounts, [admit: :operator_accounts]}, module: Axonn.Accounts.Validations.HouseAdmitsOperatorAccounts, opts: [admit: :operator_accounts], only_when_valid?: false, description: nil, message: nil, before_action?: false, always_atomic?: false, where: [], on: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Membership.Changes.AttributeGrantToActor, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Membership.Changes.RecordAuditSubject, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Membership.Changes.BroadcastMembershipChange, [message: :membership_granted]}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Resource.Changes.ReportTenant, []}, on: nil, only_when_valid?: true, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.Changes.ApplyChangedAttributes`(replay_config: `[]`)
- **`withdraw`** (`destroy`) -- **escape hatch:** manual
  - Ends a grant. Emits the audit event that names the organization it ended in.
  - change `AshEvents.Events.Changes.StoreChangesetParams`
  - change `AshEvents.Events.Changes.ApplyReplayPrimaryKey`
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Membership.Changes.RecordAuditSubject, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Membership.Changes.RecordJoinExclusion, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.Membership.Changes.BroadcastMembershipChange, [message: :membership_withdrawn]}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Resource.Changes.ReportTenant, []}, on: nil, only_when_valid?: true, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.Changes.ApplyChangedAttributes`(replay_config: `[]`)
- **`for_tenant`** (`read`)
  - Every grant referencing one organization.
  - arg `tenant_id`: `UUID`, nullable no
  - filter `tenant_id == {:_arg, :tenant_id}`
  - prepare build(options: `[sort: [granted_at: :asc]]`)
- **`for_user`** (`read`)
  - Every organization one user is a member of.
  - arg `user_id`: `UUID`, nullable no
  - filter `user_id == {:_arg, :user_id}`
  - prepare build(options: `[sort: [granted_at: :asc]]`)
- **`for_user_in_tenant`** (`read`)
  - The one membership binding a user to an organization, if it exists.
  - arg `tenant_id`: `UUID`, nullable no
  - arg `user_id`: `UUID`, nullable no
  - filter `(user_id == {:_arg, :user_id}) and (tenant_id == {:_arg, :tenant_id})`
- **`read`** (`read`, primary)
  - The actor's own grants, and no one else's. An organization's roster is `:roster_for_tenant`. 
- **`roster_for_tenant`** (`read`)
  - Every grant referencing one organization, read by a member of it.
  - arg `tenant_id`: `UUID`, nullable no
  - filter `tenant_id == {:_arg, :tenant_id}`
  - prepare build(options: `[sort: [granted_at: :asc]]`)
- **`ash_events_replay_grant_update`** (`update`)
  - Auto-generated by AshEvents for replaying grant upsert events onto existing records. Not callable outside of event replay.
  - validate `AshEvents.Events.Validations.ReplayOnly`

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `Axonn.Resource.Changes.Audit`

#### Policies

```
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  actor is an enabled operator
Then:
  authorize_if: always true
  
When:
  action == :roster_for_tenant
Then:
  authorize_if: actor is a member of the organization the request names
  
When:
  action.type == :read
Then:
  authorize_if: user_id == {:_actor, :id}
  
When:
  action == :withdraw
Then:
  authorize_if: actor is a member of the organization this membership belongs to
```

### `Axonn.Accounts.MessengerLink`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `address` | `String` | yes | yes | -- |
| `channel` | `Atom` | no | yes | -- |
| `disabled_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `disabled_reason` | `Atom` | yes | yes | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `linked_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `token_expires_at` | `UtcDatetimeUsec` | yes | no | -- |
| `token_hash` | `Binary` | yes | no | -- |
| `user_id` | `UUID` | no | yes | -- |

#### Identities

- `one_per_channel`: `user_id`, `channel`

#### Relationships

- `user` (`belongs_to`) -> `Axonn.Accounts.User`

#### Actions

- **`offer`** (`create`)
  - Issues the acting person a one-time token for linking a chat on `channel`, valid for 15 minutes; any chat already linked stays until a new one is. The token is in `__metadata__.token` of the result and nowhere else.
  - change set_attribute(attribute: `:user_id`, value: `{:_actor, :id}`)
  - change `Axonn.Accounts.MessengerLink.Changes.IssueToken`(lifetime: `900`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`at_address`** (`read`)
  - Every enabled link to one chat. Read by the bot's handler and the channel port.
  - arg `address`: `String`, nullable no
  - arg `channel`: `Atom`, nullable no
  - filter `(channel == {:_arg, :channel}) and (address == {:_arg, :address}) and is_nil(disabled_at)`
- **`by_token`** (`read`)
  - The link a token was issued for, by the token's hash. Read by the bot's handler.
  - arg `channel`: `Atom`, nullable no
  - arg `token_hash`: `Binary`, nullable no
  - filter `(channel == {:_arg, :channel}) and (token_hash == {:_arg, :token_hash})`
- **`enabled_for`** (`read`)
  - One person's enabled links. Read by the notification path, which has no actor.
  - arg `user_id`: `UUID`, nullable no
  - filter `(user_id == {:_arg, :user_id}) and not is_nil(address) and is_nil(disabled_at)`
- **`mine`** (`read`)
  - The acting person's messenger links.
  - filter `user_id == {:_actor, :id}`
- **`disable`** (`update`)
  - Stops delivery to the linked chat: the person unlinked it, sent /stop, or blocked the bot.
  - arg `reason`: `Atom`, nullable no
  - change set_attribute(attribute: `:disabled_at`, value: _opaque (function)_)
  - change set_attribute(attribute: `:disabled_reason`, value: arg(reason))
  - change `Axonn.Accounts.MessengerLink.Changes.Broadcast`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`link`** (`update`)
  - Spends an unexpired token and makes `address` the person's chat on the channel, replacing any earlier one, and switches the product's urgent subjects on there.
  - arg `address`: `String`, nullable no
  - arg `token`: `String`, nullable no
  - change `Axonn.Accounts.MessengerLink.Changes.Link`
  - change `Axonn.Accounts.MessengerLink.Changes.Broadcast`
  - change `Axonn.Resource.Changes.ReportTenant`

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- validate `Axonn.Accounts.Validations.Declared`(field: `:channel`, among: `:channels`)

#### Policies

```
When:
  action == :offer
Then:
  authorize_if: relating this.user to the actor
  
When:
  action in [:mine, :disable]
Then:
  authorize_if: record.user == actor
```

### `Axonn.Accounts.NotificationPreference`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `channel` | `Atom` | no | yes | `:email` |
| `enabled` | `Boolean` | no | yes | `false` |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `subject` | `Atom` | no | yes | -- |
| `subject_ref` | `UUID` | yes | yes | -- |
| `tenant_id` | `UUID` | no | yes | -- |
| `user_id` | `UUID` | no | yes | -- |

#### Identities

- `unique_preference`: `user_id`, `tenant_id`, `subject`, `subject_ref`, `channel`

#### Relationships

- `user` (`belongs_to`) -> `Axonn.Accounts.User`

#### Actions

- **`set`** (`create`)
  - Records one person's answer for one subject in one organization. Setting the same preference again updates that record rather than adding one.
  - change `Axonn.Resource.Changes.ReportTenant`
- **`switch_on_unless_answered`** (`create`)
  - Turns one subject on for one channel unless the person already answered for that subject and channel, whose answer stands (`accounts/FR-045`).
  - change set_attribute(attribute: `:enabled`, value: `true`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`declined_email_for`** (`read`)
  - Everyone who turned one subject off on email in one organization. Read by the notification path for a subject that is on by default.
  - arg `subject`: `Atom`, nullable no
  - arg `subject_ref`: `UUID`, nullable yes
  - arg `tenant_id`: `UUID`, nullable no
  - filter `(tenant_id == {:_arg, :tenant_id}) and (subject == {:_arg, :subject}) and (channel == :email) and (enabled == false) and ((is_nil({:_arg, :subject_ref}) and is_nil(subject_ref)) or (subject_ref == {:_arg, :subject_ref}))`
- **`enabled_for`** (`read`)
  - Everyone who asked to be told about one subject in one organization. Read by the notification path, which has no actor.
  - arg `subject`: `Atom`, nullable no
  - arg `subject_ref`: `UUID`, nullable yes
  - arg `tenant_id`: `UUID`, nullable no
  - filter `(tenant_id == {:_arg, :tenant_id}) and (subject == {:_arg, :subject}) and (enabled == true) and ((is_nil({:_arg, :subject_ref}) and is_nil(subject_ref)) or (subject_ref == {:_arg, :subject_ref}))`
- **`for_actor`** (`read`)
  - Every notification preference the acting person holds for one organization.
  - arg `tenant_id`: `UUID`, nullable no
  - filter `tenant_id == {:_arg, :tenant_id}`
  - prepare build(options: `[sort: [subject: :asc]]`)
- **`held_by`** (`read`)
  - One person's answers for one subject in one organization, every channel. Read by the notification path, which has no actor.
  - arg `subject`: `Atom`, nullable no
  - arg `subject_ref`: `UUID`, nullable yes
  - arg `tenant_id`: `UUID`, nullable no
  - arg `user_id`: `UUID`, nullable no
  - filter `(user_id == {:_arg, :user_id}) and (tenant_id == {:_arg, :tenant_id}) and (subject == {:_arg, :subject}) and ((is_nil({:_arg, :subject_ref}) and is_nil(subject_ref)) or (subject_ref == {:_arg, :subject_ref}))`
- **`on_channel`** (`read`)
  - Every answer the acting person holds on one channel, in every organization.
  - arg `channel`: `Atom`, nullable no
  - filter `channel == {:_arg, :channel}`

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- validate `Axonn.Accounts.Validations.Declared`(field: `:subject`, among: `:subjects`)
- validate `Axonn.Accounts.Validations.Declared`(field: `:channel`, among: `:channels`)

#### Policies

```
When:
  action.type == :read
Then:
  authorize_if: user_id == {:_actor, :id}
  
When:
  action.type == :create
Then:
  authorize_if: relating this.user to the actor
```

### `Axonn.Accounts.Passkey`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `aaguid` | `Binary` | yes | yes | -- |
| `backed_up?` | `Boolean` | no | yes | `false` |
| `credential_id` | `Binary` | no | yes | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | yes | _opaque (function)_ |
| `last_used_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `name` | `String` | no | yes | -- |
| `public_key` | `Binary` | no | no | -- |
| `sign_count` | `Integer` | no | no | `0` |
| `transports` | `{:array, Ash.Type.String}` | yes | yes | -- |
| `user_id` | `UUID` | no | yes | -- |

#### Identities

- `unique_credential_id`: `credential_id`

#### Relationships

- `user` (`belongs_to`) -> `Axonn.Accounts.User`

#### Actions

- **`register`** (`create`)
  - Adds a passkey from a verified registration response to a `:register` challenge.
  - arg `challenge_id`: `UUID`, nullable no
  - arg `response`: `Map`, nullable no
  - change `Axonn.Passkeys.Changes.Register`(challenges: `Axonn.Accounts.PasskeyChallenge`, owner: `:user_id`, relying_party: `:studio`, user_verification: `"preferred"`)
  - change `Axonn.Accounts.Passkey.Changes.NotifyAdded`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`remove`** (`destroy`)
  - Removes a passkey; it no longer signs anyone in.
  - change `Axonn.Resource.Changes.ReportTenant`
- **`mine`** (`read`)
  - The actor's own passkeys, oldest first.
  - filter `user_id == {:_actor, :id}`
  - prepare build(options: `[sort: [inserted_at: :asc]]`)
- **`read`** (`read`, primary)
  - Every passkey row; policies narrow it to the owner.
- **`record_use`** (`update`)
  - Records a verified sign-in: the signature counter, the backup state and the time.
  - arg `sign_count`: `Integer`, nullable no
  - change set_attribute(attribute: `:sign_count`, value: arg(sign_count))
  - change set_attribute(attribute: `:last_used_at`, value: _opaque (function)_)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`rename`** (`update`)
  - Renames a passkey.
  - change `Axonn.Resource.Changes.ReportTenant`

#### Policies

```
When:
  action == :register
Then:
  forbid_unless: actor is a customer account
  authorize_if: always true
  
When:
  action in [:read, :mine, :rename, :remove]
Then:
  authorize_if: record.user == actor
```

### `Axonn.Accounts.PasskeyChallenge`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `ceremony` | `Atom` | no | yes | -- |
| `challenge` | `Binary` | no | no | -- |
| `expires_at` | `UtcDatetimeUsec` | no | yes | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `user_id` | `UUID` | yes | yes | -- |

#### Actions

- **`issue`** (`create`)
  - Issues a single-use challenge for one ceremony.
  - change `Axonn.Passkeys.Changes.IssueChallenge`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`expunge_expired`** (`destroy`)
  - Deletes the challenges past their lifetime.
  - change filter(filter: `expires_at <= now()`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`spend`** (`destroy`)
  - Spends an unexpired challenge, returning it to exactly one caller.
  - change filter(filter: `expires_at > now()`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`read`** (`read`, primary)
  - Every challenge row; never member-reachable.

#### Policies

```
When:
  always true
Then:
  forbid_if: always true
```

### `Axonn.Accounts.Token`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `created_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `expires_at` | `UtcDatetime` | no | yes | -- |
| `extra_data` | `Map` | yes | yes | -- |
| `jti` | `String` | no | yes | -- |
| `purpose` | `String` | no | yes | -- |
| `subject` | `String` | no | yes | -- |
| `updated_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |

#### Actions

- **`revoked?`** (`action`) -- **escape hatch:** generic (`AshAuthentication.TokenResource.IsRevoked`)
  - Returns true if a revocation token is found for the provided token
  - arg `jti`: `String`, nullable yes
  - arg `token`: `String`, nullable yes
- **`revoke_jti`** (`create`)
  - Revoke a token by JTI. Creates a revocation token corresponding to the provided jti.
  - arg `jti`: `String`, nullable no
  - arg `subject`: `String`, nullable no
  - change `AshAuthentication.TokenResource.RevokeJtiChange`
- **`revoke_token`** (`create`)
  - Revoke a token. Creates a revocation token corresponding to the provided token.
  - arg `token`: `String`, nullable no
  - change `AshAuthentication.TokenResource.RevokeTokenChange`
- **`store_confirmation_changes`** (`create`)
  - arg `token`: `String`, nullable no
  - change `AshAuthentication.TokenResource.StoreConfirmationChangesChange`
- **`store_token`** (`create`)
  - Stores a token used for the provided purpose.
  - arg `token`: `String`, nullable no
  - change `AshAuthentication.TokenResource.StoreTokenChange`
- **`expunge_expired`** (`destroy`)
  - Deletes expired tokens.
  - change filter(filter: `expires_at < now()`)
- **`expired`** (`read`)
  - Look up all expired tokens.
  - filter `expires_at < now()`
- **`get_confirmation_changes`** (`read`)
  - arg `jti`: `String`, nullable no
  - prepare `AshAuthentication.TokenResource.GetConfirmationChangesPreparation`
- **`get_token`** (`read`)
  - Look up a token by JTI or token, and an optional purpose.
  - arg `jti`: `String`, nullable yes
  - arg `purpose`: `String`, nullable yes
  - arg `token`: `String`, nullable yes
  - prepare `AshAuthentication.TokenResource.GetTokenPreparation`
- **`read`** (`read`, primary)
  - Every token row. Only AshAuthentication reaches it, because its own interaction check is the single bypass this resource's policies admit. 
- **`read_expired`** (`read`)
  - filter `expires_at < now()`
- **`revoke_all_stored_for_subject`** (`update`)
  - Revokes all stored tokens for a specific subject.
  - arg `subject`: `String`, nullable no
  - change `AshAuthentication.TokenResource.RevokeAllStoredForSubjectChange`

#### Policies

```
When:
  AshAuthentication is performing this interaction
Then:
  authorize_if: always true
```

### `Axonn.Accounts.User`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `confirmed_at` | `UtcDatetimeUsec` | yes | no | -- |
| `email` | `CiString` | no | yes | -- |
| `hashed_password` | `String` | yes | no | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `locale` | `Axonn.Accounts.Locale` | no | yes | `:en` |
| `operator_id` | `UUID` | yes | yes | -- |
| `passkey_offer_declined_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `platform_role` | `Atom` | yes | yes | -- |
| `sign_in_locked_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `sign_in_locked_reason` | `String` | yes | yes | -- |

#### Identities

- `unique_email`: `email`
- `unique_operator`: `operator_id`

#### Relationships

- `memberships` (`has_many`) -> `Axonn.Accounts.Membership`
- `passkeys` (`has_many`) -> `Axonn.Accounts.Passkey`
- `session_tokens` (`has_many`) -> `Axonn.Accounts.Token`

#### Actions

- **`log_out_everywhere`** (`action`) -- **escape hatch:** generic (`AshAuthentication.AddOn.LogOutEverywhere.Action`)
  - arg `user`: `Struct`, nullable no
- **`request_password_reset_token`** (`action`) -- **escape hatch:** generic (`AshAuthentication.Strategy.Password.RequestPasswordReset`)
  - Send password reset instructions to a user if they exist.
  - arg `email`: `CiString`, nullable no
- **`establish_local_identity`** (`create`)
  - Create the single local user of a self-contained deployment.
  - arg `email`: `CiString`, nullable no
  - arg `password`: `String`, nullable no
  - change set_attribute(attribute: `:email`, value: arg(email))
  - change `AshAuthentication.Strategy.Password.HashPasswordChange`(strategy_name: `:password`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`provision_for_operator`** (`create`)
  - The studio account of one operator (`operators/FR-010`): the reserved address, no password, confirmed, and a membership in the operator's house tenant. Called only by `Axonn.Operators.Changes.ProvisionStudioAccount` and `Axonn.Operators.studio_account/1`; idempotent on `unique_operator`. 
  - arg `house_tenant_id`: `UUID`, nullable no
  - arg `operator_id`: `UUID`, nullable no
  - change set_attribute(attribute: `:operator_id`, value: arg(operator_id))
  - change `Axonn.Accounts.User.Changes.ProvisionOperatorAccount`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`register_with_password`** (`create`)
  - Register a new user with a email and password.
  - arg `email`: `CiString`, nullable no
  - arg `password`: `String`, nullable no
  - arg `password_confirmation`: `String`, nullable no
  - change set_attribute(attribute: `:email`, value: arg(email))
  - change set_attribute(attribute: `:locale`, value: _opaque (function)_)
  - validate match(attribute: `:email`, message: `"must match ~r/^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$/"`, match: _opaque (Spark.Regex.cache/2)_)
  - validate `Axonn.Accounts.User.Validations.NotOperatorAccount`(check: `:address`)
  - change `AshAuthentication.Strategy.Password.HashPasswordChange`
  - change `AshAuthentication.GenerateTokenChange`
  - validate `AshAuthentication.Strategy.Password.PasswordConfirmationValidation`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`for_operator`** (`read`)
  - The studio account of one operator (`operators/FR-010`), if it has one.
  - arg `operator_id`: `UUID`, nullable no
  - filter `operator_id == {:_arg, :operator_id}`
- **`for_shared_organization`** (`read`)
  - The accounts holding a grant in one organization.
  - arg `tenant_id`: `UUID`, nullable no
  - filter `exists(memberships, tenant_id == {:_arg, :tenant_id})`
  - prepare build(options: `[sort: [email: :asc]]`)
- **`get_by_email`** (`read`)
  - Looks up a customer account by its email
  - arg `email`: `CiString`, nullable no
  - filter `{:_ref, [], :email} == {:_arg, :email}`
  - prepare `Axonn.Accounts.User.Preparations.NotOperatorAccount`
- **`get_by_subject`** (`read`)
  - Get a user by the subject claim in a JWT
  - arg `subject`: `String`, nullable no
  - prepare `Axonn.Accounts.User.Preparations.RefuseLocked`
  - prepare `AshAuthentication.Preparations.FilterBySubject`
- **`read`** (`read`, primary)
  - The actor's own user row, plus the reads AshAuthentication performs while it signs someone in. Users who share an organization with the actor are `:for_shared_organization`. 
- **`sign_in_with_passkey`** (`read`)
  - Attempt to sign in with a passkey (`accounts/FR-028`).
  - arg `challenge_id`: `UUID`, nullable no
  - arg `response`: `Map`, nullable no
  - filter `not is_nil(confirmed_at)`
  - prepare `Axonn.Accounts.User.Preparations.RefuseLocked`
  - prepare `Axonn.Accounts.User.Preparations.NotOperatorAccount`
  - prepare `Axonn.Passkeys.Preparations.VerifyPasskey`(strategy: `:passkey`)
- **`sign_in_with_password`** (`read`)
  - Attempt to sign in using a email and password.
  - arg `email`: `CiString`, nullable no
  - arg `password`: `String`, nullable no
  - prepare `Axonn.Accounts.User.Preparations.RefuseLocked`
  - prepare `Axonn.Accounts.User.Preparations.NotOperatorAccount`
  - prepare `AshAuthentication.Strategy.Password.SignInPreparation`
- **`sign_in_with_remember_me`** (`read`)
  - Attempt to sign in using a remember me token.
  - arg `token`: `String`, nullable no
  - prepare `Axonn.Accounts.User.Preparations.RefuseLocked`
  - prepare `Axonn.Accounts.User.Preparations.NotOperatorAccount`
  - prepare `AshAuthentication.Strategy.RememberMe.SignInPreparation`
- **`sign_in_with_token`** (`read`)
  - Attempt to sign in using a short-lived sign in token.
  - arg `token`: `String`, nullable no
  - prepare `Axonn.Accounts.User.Preparations.RefuseLocked`
  - prepare `Axonn.Accounts.User.Preparations.NotOperatorAccount`
  - prepare `AshAuthentication.Strategy.Password.SignInWithTokenPreparation`
- **`change_locale`** (`update`)
  - Sets the language a person reads the product in (`accounts/FR-010`). The person's own choice when they make one in the product, and the browser's request on their first confirmed sign-in; an explicit choice is never overwritten by a later request's header. 
  - arg `locale`: `Axonn.Accounts.Locale`, nullable no
  - change set_attribute(attribute: `:locale`, value: arg(locale))
  - change `Axonn.Resource.Changes.ReportTenant`
- **`change_password`** (`update`)
  - Replaces a signed-in account's password, proving possession of the old one first. Accepts no attribute: the current password, the new one and its confirmation are all arguments, the confirmation must match, the current password is checked against the stored hash, and only the hash of the new one is written. Mints no token — the session that called this stays the session it was. 
  - arg `current_password`: `String`, nullable no
  - arg `password`: `String`, nullable no
  - arg `password_confirmation`: `String`, nullable no
  - validate confirm(field: `:password`, confirmation: `:password_confirmation`)
  - validate `AshAuthentication.Strategy.Password.PasswordValidation`(password_argument: `:current_password`, strategy_name: `:password`)
  - change `AshAuthentication.Strategy.Password.HashPasswordChange`(strategy_name: `:password`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`confirm`** (`update`)
  - Confirms the address the mailed link was sent to, and signs in.
  - arg `confirm`: `String`, nullable no
  - validate `Axonn.Accounts.User.Validations.NotLocked`
  - change `AshAuthentication.AddOn.Confirmation.ConfirmChange`
  - change `AshAuthentication.GenerateTokenChange`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`decline_passkey_offer`** (`update`)
  - Stops the passkey offer for 90 days, on every browser (`studio/FR-359`).
  - change set_attribute(attribute: `:passkey_offer_declined_at`, value: _opaque (function)_)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`end_operator_sessions`** (`update`)
  - Ends every session of an operator's studio account when the operator is disabled (`operators/FR-002/S4`): its stored tokens, the handoff tokens among them, are revoked and its open studio views leave. 
  - validate present(attributes: `[:operator_id]`, exactly: `1`)
  - change `Axonn.Accounts.User.Changes.EndSessions`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`grant_platform_role`** (`update`) -- **escape hatch:** manual
  - Gives a user a platform role (`accounts/FR-020`). Reachable only from the operator command `mix axonn.accounts.grant_role` and its release counterpart; recorded in `Axonn.Accounts.Event` with the previous role. 
  - arg `role`: `Atom`, nullable no
  - change `AshEvents.Events.Changes.StoreChangesetParams`
  - change `AshEvents.Events.Changes.ApplyReplayPrimaryKey`
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.User.Changes.RecordPreviousRole, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Ash.Resource.Change.SetAttribute, [value: {:_arg, :role}, attribute: :platform_role]}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Resource.Changes.ReportTenant, []}, on: nil, only_when_valid?: true, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.Changes.ApplyChangedAttributes`(replay_config: `[]`)
- **`lock_sign_in`** (`update`)
  - Stops a person signing in (`accounts/FR-022`). Sets the lock, revokes every token stored for them in the same transaction so each open session's next request is signed out, and after commit sends their open LiveViews to sign-in. Memberships, projects and designs are untouched. An operator's act, with a reason, audited. 
  - arg `reason`: `String`, nullable no
  - change set_attribute(attribute: `:sign_in_locked_at`, value: _opaque (function)_)
  - change set_attribute(attribute: `:sign_in_locked_reason`, value: arg(reason))
  - change `Axonn.Accounts.User.Changes.EndSessions`
  - change `Axonn.Resource.Changes.Audit`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`reset_password_with_token`** (`update`)
  - Sets a new password on the strength of a reset token instead of the old password, for the account that can no longer supply one. The token is validated first, the new password must match its confirmation, only its hash is written, and an authentication token is generated — so a successful reset also signs the account in. 
  - arg `password`: `String`, nullable no
  - arg `password_confirmation`: `String`, nullable no
  - arg `reset_token`: `String`, nullable no
  - validate `AshAuthentication.Strategy.Password.ResetTokenValidation`
  - validate `Axonn.Accounts.User.Validations.NotLocked`
  - validate `Axonn.Accounts.User.Validations.NotOperatorAccount`
  - validate `AshAuthentication.Strategy.Password.PasswordConfirmationValidation`
  - change `AshAuthentication.Strategy.Password.HashPasswordChange`
  - change `AshAuthentication.GenerateTokenChange`
  - change `Axonn.Accounts.User.Changes.NoteFirstConfirmation`
  - change `Axonn.Accounts.User.Changes.SignInAfterCommit`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`revoke_platform_role`** (`update`) -- **escape hatch:** manual
  - Takes a user's platform role away (`accounts/FR-020`). Takes effect on the person's next request without signing them out (`accounts/FR-021`). 
  - change `AshEvents.Events.Changes.StoreChangesetParams`
  - change `AshEvents.Events.Changes.ApplyReplayPrimaryKey`
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Accounts.User.Changes.RecordPreviousRole, []}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Ash.Resource.Change.SetAttribute, [value: nil, attribute: :platform_role]}, on: nil, only_when_valid?: false, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.ReplayChangeWrapper`(change: `%Ash.Resource.Change{change: {Axonn.Resource.Changes.ReportTenant, []}, on: nil, only_when_valid?: true, description: nil, always_atomic?: false, where: [], __spark_metadata__: :_elided}`)
  - change `AshEvents.Events.Changes.ApplyChangedAttributes`(replay_config: `[]`)
- **`unlock_sign_in`** (`update`)
  - Lets a locked person sign in again (`accounts/FR-022`). Sessions the lock ended stay ended. An operator's act, with a reason, audited. 
  - arg `reason`: `String`, nullable no
  - change atomic(attribute: `:sign_in_locked_at`, expr: `nil`, cast_atomic?: `true`)
  - change atomic(attribute: `:sign_in_locked_reason`, expr: `nil`, cast_atomic?: `true`)
  - change `Axonn.Resource.Changes.Audit`
  - change `Axonn.Resource.Changes.ReportTenant`

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `AshAuthentication.AddOn.Confirmation.ConfirmationHookChange`(strategy_name: `:confirm_new_user`)
- change `AshAuthentication.AddOn.LogOutEverywhere.OnPasswordChange` when changing(field: `:hashed_password`, touching?: `true`)

#### Policies

```
When:
  AshAuthentication is performing this interaction
Then:
  authorize_if: always true
  
When:
  action in [:grant_platform_role, :revoke_platform_role]
Then:
  authorize_if: actor.platform_role_grant? == true
  
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  action.type == :read
Then:
  authorize_if: actor is an enabled operator
  
When:
  action == :lock_sign_in
Then:
  forbid_unless: actor confirmed a second factor in the last 10 minutes
  authorize_if: actor is an enabled operator
  
When:
  action == :unlock_sign_in
Then:
  authorize_if: actor is an enabled operator
  
When:
  action == :for_shared_organization
Then:
  authorize_if: actor is a member of the organization the request names
  
When:
  action == :change_locale
Then:
  authorize_if: id == {:_actor, :id}
  
When:
  action == :decline_passkey_offer
Then:
  authorize_if: id == {:_actor, :id}
  
When:
  action.type == :read
Then:
  authorize_if: id == {:_actor, :id}
```

<!-- ash-derived:end -->
