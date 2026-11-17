## MODIFIED Requirements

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

## REMOVED Requirements

### Requirement: `accounts/FR-013` — an organization's claim on an email domain admits nobody until the platform has proved control of it, and a member may claim only the domain of their own address

**Reason**: no product offers joining an organization by a verified email
domain; the claim, its verification and the join route are removed.

**Migration**: an organization admits people by invitation (`accounts/FR-012`).
