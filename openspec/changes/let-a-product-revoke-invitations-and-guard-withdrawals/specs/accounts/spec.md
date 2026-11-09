## ADDED Requirements

### Requirement: `accounts/FR-075` - a member revokes a pending invitation

A member whom the product's access model allows to invite SHALL be able to revoke a pending invitation of their organization. A revoked invitation SHALL NOT be pending, SHALL be refused on acceptance with the reason that it was revoked, and SHALL NOT be resendable. An accepted invitation SHALL NOT be revocable. When a revoke and an acceptance of the same invitation arrive at the same moment, exactly one SHALL take effect.

#### Scenario: a link sent to the wrong address {#accounts/FR-075/S1}
- **GIVEN** member W of organization O and a pending invitation from O to x@example.com
- **WHEN** W revokes it and x@example.com then opens the link and accepts
- **THEN** the acceptance is refused as revoked, x@example.com is not a member of O, and O's pending invitations do not list it

#### Scenario: a revoked invitation is not resent {#accounts/FR-075/S2}
- **GIVEN** the revoked invitation
- **WHEN** an operator resends it
- **THEN** the resend is refused, no invitation is created and no mail is sent

#### Scenario: a member the product refuses {#accounts/FR-075/S3}
- **GIVEN** a product whose authority answers `false` for `:revoke` by member N of O, and a pending invitation from O
- **WHEN** N revokes it
- **THEN** the revoke is refused as forbidden and the invitation is still pending

#### Scenario: revoke and accept at once {#accounts/FR-075/S4}
- **GIVEN** a pending invitation from O to x@example.com
- **WHEN** W revokes it and x@example.com accepts it at the same moment
- **THEN** either the invitation is revoked and x@example.com is not a member, or it is accepted and the revoke is refused as already accepted

### Requirement: `accounts/FR-076` - a grant names its invitation

A membership granted by accepting an invitation SHALL let the product's `granted/3` read that invitation's id from the grant. A grant made any other way SHALL read no invitation id.

#### Scenario: the product applies the invitation's own data {#accounts/FR-076/S1}
- **GIVEN** a product whose `granted/3` reads the invitation id, and invitation I from O to x@example.com
- **WHEN** x@example.com accepts I
- **THEN** `granted/3` is told the grant came by invitation and reads I's id

#### Scenario: a founder's grant {#accounts/FR-076/S2}
- **GIVEN** the same product
- **WHEN** a person founds organization Q and is granted its membership
- **THEN** `granted/3` reads no invitation id

### Requirement: `accounts/FR-077` - a product guards a withdrawal

When a product's authority exports `withdrawing/2`, every withdrawal of a membership by a person, their own included, SHALL ask it inside the withdrawal's transaction with the membership and the acting person. Any answer but `:ok`, a raise included, SHALL refuse the withdrawal and leave the membership in place, with the product's message when it gave one. A withdrawal by an operator or by the platform SHALL NOT ask it.

#### Scenario: the last administrator cannot leave {#accounts/FR-077/S1}
- **GIVEN** organization O with administrators A and B, and a product whose `withdrawing/2` refuses a withdrawal that would leave O with no administrator
- **WHEN** A and B each withdraw their own membership at the same moment
- **THEN** exactly one withdrawal succeeds, the other is refused with the product's message, and O keeps one administrator

#### Scenario: an ordinary member leaves {#accounts/FR-077/S2}
- **GIVEN** the same product and member M of O who is not an administrator
- **WHEN** M withdraws M's own membership
- **THEN** M is no longer a member of O

#### Scenario: an operator withdraws {#accounts/FR-077/S3}
- **GIVEN** the same product and O with A as its only administrator
- **WHEN** an operator withdraws A's membership
- **THEN** A is no longer a member of O and `withdrawing/2` was not asked
