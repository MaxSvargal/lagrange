## MODIFIED Requirements

### Requirement: `accounts/FR-005` — a member may put a name to the other members, and to nothing else

A member of an organization SHALL be able to read the accounts behind the grants
referencing that organization. Someone who is not a member of that organization
SHALL learn nothing from the same request.

Evidence: [2026-09-10-organization-settings](../../changes/archive/2026-09-10-organization-settings/specs/accounts/spec.md).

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

Evidence: [2026-09-16-deliver-identity-mail-through-unisender](../../changes/archive/2026-09-16-deliver-identity-mail-through-unisender/specs/accounts/spec.md).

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

### Requirement: `accounts/FR-054` — membership decides only whether a scope may be built

Membership SHALL decide whether a scope may be built and SHALL filter no
data. Identity resources (users, memberships) SHALL never be tenant-scoped.

#### Scenario: identity resources are not tenant-scoped {#accounts/FR-054/S1}
- **WHEN** the multitenancy strategy of `Lagrange.Accounts.User` and `Lagrange.Accounts.Membership` is read
- **THEN** neither is tenant-scoped
