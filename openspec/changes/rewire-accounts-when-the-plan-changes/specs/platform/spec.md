## ADDED Requirements

### Requirement: `platform/FR-224` - the account claim and the role matrix follow the plan

When the generator wires accounts into an application, the claim SHALL
name exactly the plan's entities that follow their visitor into an
account, and the role matrix SHALL hold exactly the plan's roles and
organization-scoped operations, whenever the file is still what the
generator wrote. A file a person edited SHALL be kept as they left it,
and the generator SHALL name it and what the plan now wants.

#### Scenario: an entity rescoped to its organization leaves the claim {#platform/FR-224/S1}
- **GIVEN** an application whose unedited claim names `Task`, and a plan that now scopes `Task` to the organization
- **WHEN** the accounts wiring is applied
- **THEN** the claim names no `Task`

#### Scenario: a new role reaches the matrix {#platform/FR-224/S2}
- **GIVEN** an application with organizations and an unedited role matrix, and a plan that adds the role `viewer`
- **WHEN** the accounts wiring is applied
- **THEN** the matrix holds `viewer` with the plan's operations

#### Scenario: an edited claim is kept {#platform/FR-224/S3}
- **GIVEN** an application whose claim a person edited, and a plan that changes which entities follow the account
- **WHEN** the accounts wiring is applied
- **THEN** the claim is byte for byte as the person left it, and a notice names its path and the plan's entities

### Requirement: `platform/FR-225` - applying a plan rewires accounts

When `mix lagrange_gen.gen.plan` applies a plan with accounts, it SHALL
apply the account wiring again from that plan, and its report SHALL list
every file the wiring changed. A plan that changes no scope or role
SHALL change no account file.

#### Scenario: an entity moved to its organization is neither seeded nor claimed {#platform/FR-225/S1}
- **GIVEN** a generated application with accounts whose `Task` follows the account
- **WHEN** `mix lagrange_gen.gen.plan` applies a plan that scopes `Task` to the organization
- **THEN** the claim names no `Task`, the design seeds create no task, and both files are in the task's list of changed files

#### Scenario: an unchanged plan changes no account file {#platform/FR-225/S2}
- **GIVEN** the application of S1
- **WHEN** `mix lagrange_gen.gen.plan` applies its own plan again
- **THEN** no file under `lib/<app>/accounts/` changes
