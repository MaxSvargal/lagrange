## ADDED Requirements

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
