## ADDED Requirements

### Requirement: `accounts/FR-056` — a platform member action asks the product's authority

When the product declaration names an authority, every platform action
that admits an organization's members (inviting, withdrawing a membership,
claiming, releasing or switching joining for an email domain, and reading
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

An authority call that raises, exits, exceeds its time budget or returns
anything other than `true` SHALL refuse the action. The refusal SHALL be a
field-free error that names neither the product's roles nor the reason
the authority gave, and SHALL be logged for operators with the action and
the organization.

#### Scenario: a raising authority refuses {#accounts/FR-057/S1}
- **GIVEN** an authority that raises for `:withdraw`
- **WHEN** a member withdraws another member
- **THEN** the withdrawal is refused, the membership remains, and the operator log names `:withdraw` and the organization

### Requirement: `accounts/FR-058` — the product is told of each grant inside the grant's transaction

When a membership is granted, whether by creating an organization,
accepting an invitation or joining through a claimed email domain, the
platform SHALL call the authority's grant callback with the membership and
the way it was granted, inside the grant's transaction. A callback that
fails SHALL roll the grant back, so no membership exists without what the
product wrote for it.

#### Scenario: the creator's role is written with the organization {#accounts/FR-058/S1}
- **GIVEN** an authority whose grant callback writes an owner role for a membership granted by creation
- **WHEN** a person creates an organization
- **THEN** the membership and the owner role are both written, and when the callback fails neither is
