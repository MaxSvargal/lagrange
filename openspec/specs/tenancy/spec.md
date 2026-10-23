# tenancy Specification

## Purpose
Tenant identity, state and isolation — the contract every other capability
builds on, and the scope that must be passed explicitly rather than inherited.
The structure lives in `Axonn.Tenancy` and is derived by
`mix openspec.ash.sync`; this prose carries only what the DSL cannot say.

## Requirements

<!-- Prose here carries only what the DSL cannot express; anything restating a
     declared attribute, constraint, identity, action, policy or state is a
     defect under Principle III rather than coverage. Requirements arrive with
     the changes that need them.

     This comment used to say the section was deliberately empty and that
     `openspec validate` would fail on it by design. Neither is true since
     requirements arrived here, and `@tolerated_openspec_failures` in `mix.exs`
     is empty. Updated 2026-09-17 when `remediate-architecture-review` was
     archived. -->

### Requirement: An account SHALL carry a plan, set by the platform and never by the tenant

A tenant SHALL carry a plan drawn from a closed set. It SHALL be writable only
through a platform action; no tenant-facing path SHALL set or change it.

The platform action that sets it SHALL be one of two: applying the tenant's
subscription as the payment provider reports it (`billing/FR-003`), where an
active subscription to a paid plan means paid and anything else means free; or
an operator's recorded override (`tenancy/FR-010`). A tenant's checkout at the
provider is not a tenant-facing path that sets the plan: the plan changes only
when the provider's confirmation is applied.

An account whose plan has never been set SHALL be on the free plan. There is no
unclassified state: a plan the platform cannot determine is one it must be safe
to be wrong about, and free is the value whose consequences are bounded.

#### Scenario: A new account is on the free plan
- **WHEN** a tenant is created
- **THEN** its plan is free

#### Scenario: A tenant cannot change its own plan
- **WHEN** a tenant actor attempts to set a plan through any action available to it
- **THEN** the attempt is refused

#### Scenario: A confirmed subscription sets the plan
- **WHEN** the provider's confirmation of an active subscription to a paid plan is applied for a tenant with no override
- **THEN** the tenant's plan is paid

### Requirement: Changing an account's plan SHALL take effect on its environments

A plan change that leaves the account's environments running on the old terms
has changed nothing that matters. Every environment belonging to the account
SHALL have its availability re-derived as part of the change.

#### Scenario: An upgrade stops production environments being stopped
- **WHEN** an account with a production environment moves from the free plan to a paid one
- **THEN** that environment's availability mode is always-running

#### Scenario: A downgrade makes production environments stoppable
- **WHEN** an account with a production environment moves from a paid plan to the free one
- **THEN** that environment's availability mode is on-demand
- **AND** it becomes eligible for the idle sweep

#### Scenario: A plan change leaves non-production environments alone
- **WHEN** an account's plan changes in either direction
- **THEN** the availability mode of its development and staging environments is unchanged

#### Scenario: A plan change does not disturb a running sandbox directly
- **WHEN** an account's plan changes
- **THEN** no sandbox is stopped as part of the plan change itself
- **AND** any stop that follows is the idle sweep's, on the ordinary terms

### Requirement: `tenancy/FR-001` — two planes, two logical databases, no tenant schemas

Platform data (tenants, runs, metering, identity, routing — every `Axonn.*` resource)
lives in the platform's own logical database, isolated per tenant by attribute scoping
and policies. Tenant application data lives in separate logical databases provisioned
per sandbox through the sandbox data store. The platform database SHALL NOT contain
per-tenant schemas, and no platform resource may adopt schema-based (context)
multitenancy.

This retires the schema-per-tenant machinery (schema rollouts, per-tenant migration
fan-out, schema reconciliation, the drop-schema offboarding path). The reasons already
recorded in resource moduledocs — that `DROP SCHEMA … CASCADE` destroys billing and
audit evidence — become the rule rather than per-resource exceptions. The decision, the
two-stage retirement it prescribes and the trade it accepts are recorded in
`openspec/adr/0003-two-planes-two-logical-databases.md`.

#### Scenario: provisioning a tenant creates no schema {#tenancy/FR-001/S1}

- **WHEN** a tenant is provisioned
- **THEN** no `tenant_*` schema is created in the platform database
- **AND** the tenant is usable with attribute-scoped platform resources alone

#### Scenario: offboarding destroys no evidence {#tenancy/FR-001/S2}

- **WHEN** a tenant is offboarded
- **THEN** no `DROP SCHEMA` runs against the platform database
- **AND** metering, identity and authorization records for the tenant remain readable
  (deidentified where the offboarding requirements already say so)

### Requirement: `tenancy/FR-002` — the reconciler watches lifecycle state, not schemas

The periodic tenancy reconciler's job is lifecycle-state convergence (stranded tenants,
expired provision claims). It SHALL NOT enumerate or reconcile database schemas. Any
enumeration of tenants for maintenance work MUST filter to states where the work
applies — a stranded or offboarding tenant must not be able to fail a maintenance pass
for every other tenant.

#### Scenario: one broken tenant does not fail the fleet's pass {#tenancy/FR-002/S1}

- **WHEN** the reconciler runs while one tenant row is in a stranded or offboarding state
- **THEN** maintenance for the remaining tenants completes
- **AND** the broken tenant is reported, not silently skipped

### Requirement: `tenancy/FR-008` — the operator bypass sits beside the platform-admin bypass and does not replace it

A resource that adopts operator access SHALL authorize both the system platform-admin actor (`tenancy/FR-006`) and an enabled operator (`operators/FR-003`). Adding the operator bypass SHALL NOT change what any system actor, curator or customer user may do.

Tenant isolation for customer users SHALL be unchanged: a customer user SHALL still read and write only their own tenant's records.

#### Scenario: a curator is still not an operator {#tenancy/FR-008/S1}

- **WHEN** a user with the curator role reads another tenant's record on a resource that adopts operator access
- **THEN** the read is refused, as before

### Requirement: `tenancy/FR-009` — there is exactly one house tenant, and it exists before any operator work

The platform SHALL hold at most one house tenant. It SHALL be created by the first operator command that needs it, and creating it again SHALL return the existing one rather than create a second. No database migration or deploy step SHALL create it, so a freshly migrated database still holds no organization (`deployment/FR-005`).

#### Scenario: a second creation returns the first {#tenancy/FR-009/S1}

- **WHEN** the house tenant is ensured twice
- **THEN** exactly one house tenant exists

### Requirement: `tenancy/FR-010` — an operator's plan override is recorded as an override and wins until cleared

An operator MAY set a tenant's plan by hand as an override, with a reason. While an override stands, subscription changes SHALL NOT move the tenant's plan. The override SHALL be shown wherever the tenant's plan is shown, and clearing it SHALL return the tenant to the plan its subscription implies.

#### Scenario: an override survives a subscription event {#tenancy/FR-010/S1}

- **WHEN** a tenant with an operator override to paid receives a subscription cancellation
- **THEN** the tenant's plan stays paid and the override is still shown

#### Scenario: clearing an override follows the subscription {#tenancy/FR-010/S2}

- **WHEN** an operator clears the override of a tenant with no active subscription
- **THEN** the tenant's plan is free

### Requirement: `tenancy/FR-011` — an operator's suspend, resume or offboard carries its reason into the tenant's history

When an operator suspends, resumes or begins offboarding a tenant, the reason SHALL be recorded with the transition and SHALL appear in the tenant's audit events, naming the operator. The same transitions made by a system actor SHALL keep working without a reason.

Members of a suspended tenant SHALL be told the organization is suspended when they sign in. The operator's reason SHALL NOT be shown to them.

#### Scenario: the reason is in the tenant's history {#tenancy/FR-011/S1}

- **WHEN** an operator suspends a tenant with the reason "chargeback"
- **THEN** the tenant's audit events show the suspension, the operator and "chargeback"

#### Scenario: members do not see the operator's reason {#tenancy/FR-011/S2}

- **WHEN** a member of a suspended tenant signs in
- **THEN** they are told the organization is suspended, and the reason is not shown

### Requirement: `tenancy/FR-013` — an organization's name is unique to the account that founded it, not across the platform

Two organizations founded by different accounts MAY have the same name. Two
organizations founded by the same account MUST NOT.

The reason: a name is how a member tells their own organizations apart. It is
not an address. Nothing routes, bills or authorizes by an organization's name.
A platform-wide uniqueness rule therefore makes every account compete for
"Default" and "Acme", and it forces the platform to found organizations under
invented names (`accounts/FR-016`). It also tells an outsider which names are
already taken, which is information about other tenants.

Entering an existing organization by submitting its name MUST still be limited
to that organization's members and its founder. Scoping uniqueness to the
founder makes this structural: a name can collide only with an organization
the submitting account founded.

The house organization (`tenancy/FR-009`) has no founding account. It MUST
remain unique by its own identity. An ordinary organization named "Axonn" MUST
NOT be refused on its account.

#### Scenario: two accounts each found "Default" {#tenancy/FR-013/S1}
- **WHEN** two different accounts each create an organization named Default
- **THEN** both creations succeed, and each account is a member of its own
  organization only

#### Scenario: one account cannot found the same name twice {#tenancy/FR-013/S2}
- **WHEN** an account that founded an organization named Default submits the
  name Default again
- **THEN** no second organization is created, and the submission enters the
  organization it already founded

#### Scenario: another account's name reveals nothing {#tenancy/FR-013/S3}
- **WHEN** an account submits a name that only another account's organization
  holds
- **THEN** a new organization is created for the submitting account
- **AND** the submitting account gains no membership in the other organization

### Requirement: `tenancy/FR-012` — an account's plan is one of the sold plans, and every plan but Free pays

A tenant's plan, and an operator's override of it, SHALL be one of the plans
of `billing/FR-008`. The subscription mirror SHALL set the plan the
subscription names. Where the platform needs only whether an account pays
(a production environment's availability), every plan but Free SHALL count
as paying.

An account recorded on the former paid plan SHALL be moved to Pro, the
nearest sold plan; an account on Free stays on Free. The same move SHALL
apply to overrides, plan caps and plan-scoped profile layers, so no record
is left naming a plan that no longer exists.

#### Scenario: a Business account's production environment stays up {#tenancy/FR-012/S1}

- **WHEN** an account on Business has a production environment
- **THEN** that environment's availability mode is always-running
- **AND** on Free it is on-demand

#### Scenario: a paid account becomes Pro {#tenancy/FR-012/S2}

- **WHEN** the data written before this change holds an account on the former paid plan and one on Free
- **THEN** after the migration the first is on Pro and the second is on Free

### Requirement: `tenancy/FR-014` — offboarding stops an organization's billing, and it can be finished

Beginning an organization's offboarding SHALL ask the payment provider to cancel every subscription the organization holds that is not already canceled. The request SHALL be made in the background and retried, so that a provider that is unreachable does not stop the offboarding from beginning.

Finalizing an organization's offboarding SHALL be refused while the provider has not confirmed each of its subscriptions canceled, with a reason that names the subscription and the state it is in and says that cancellation was requested. A refused finalize SHALL leave the organization in offboarding and SHALL de-identify nothing. When billing is not configured, no subscription SHALL block finalizing.

Finalizing SHALL complete for an organization that held subscriptions, canceled or not: the organization's row is removed, its subscription history remains, and its metering records are de-identified (`metering/FR-029`).

#### Scenario: offboarding asks the provider to cancel {#tenancy/FR-014/S1}

- **WHEN** an operator begins the offboarding of an organization with an active subscription
- **THEN** the provider is asked to cancel that subscription, once, and the organization is in offboarding

#### Scenario: an unreachable provider does not stop offboarding {#tenancy/FR-014/S2}

- **WHEN** the provider's answer to the cancellation is an error
- **THEN** the organization is in offboarding, and the cancellation is retried until the provider answers

#### Scenario: finalizing waits for the provider {#tenancy/FR-014/S3}

- **WHEN** an operator finalizes an organization whose subscription the provider has not yet confirmed canceled
- **THEN** the finalize is refused with the subscription and its state named, the organization stays in offboarding, and its records are not de-identified

#### Scenario: finalizing completes once the provider confirms {#tenancy/FR-014/S4}

- **WHEN** the provider's cancellation is applied and the operator finalizes again
- **THEN** the organization's row is removed, its subscription row remains as canceled, and its consumption records are de-identified

#### Scenario: an organization without a subscription finalizes as before {#tenancy/FR-014/S5}

- **WHEN** an organization that never held a subscription is finalized
- **THEN** it completes with no request to the provider

### Requirement: `tenancy/FR-015` — finalizing an organization's offboarding removes what it made

Finalizing an organization's offboarding (`tenancy/FR-014`) SHALL lead to the
removal of everything the organization made. That means every record of its
content, every stored object under its tenant prefix, and its workspace
directory. Its content includes runs and everything recorded about them,
conversations and their messages, plans, decision gates, designs, assets and
tags, templates and captures, the registry records of its sandboxes, domain
registrations, project labels, reply suggestions, notification preferences,
invitations, email-domain claims, join exclusions, admissions and client errors.

The removal SHALL keep the organization's billing records, its de-identified
metering records (`metering/FR-029`), authorization records and operator audit
events. Each table keyed by an organization SHALL be either
removed or listed as kept with a reason. A table that is neither SHALL fail the
build.

The removal SHALL run in the background, after the finalize has committed.
Finalizing SHALL NOT wait for it, and a failure to remove SHALL NOT undo or
refuse the finalize. A removal that fails part-way SHALL be retried until it
completes, and running it again after it has completed SHALL succeed and remove
nothing more. Stored objects and the workspace SHALL be removed before the
records, so a failure leaves records that a retry can still find.

A record or object written for the organization after the removal first runs,
by work already in flight when the finalize committed, SHALL be removed by a
later pass.

Removing an organization's content SHALL NOT remove or alter any other
organization's content.

#### Scenario: finalizing removes the organization's content {#tenancy/FR-015/S1}

- **WHEN** an organization that has a project, a conversation, a run with
  transcript events, and a sandbox environment is finalized, and the removal runs
- **THEN** none of those records exists, and the same records of another
  organization are unchanged

#### Scenario: the kept records are kept {#tenancy/FR-015/S2}

- **WHEN** an organization that holds a consumption record is finalized, and the
  removal runs
- **THEN** the consumption record remains, de-identified, with its amount

#### Scenario: stored objects and the workspace go too {#tenancy/FR-015/S3}

- **WHEN** an organization with an object under its tenant prefix and a file in
  its workspace directory is finalized, and the removal runs
- **THEN** the object is not retrievable and the directory does not exist, and
  another organization's object under its own prefix is still retrievable

#### Scenario: a second removal succeeds and removes nothing more {#tenancy/FR-015/S4}

- **WHEN** the removal for a finalized organization runs again after it has
  completed
- **THEN** it succeeds, and another organization's content is unchanged

#### Scenario: finalizing does not wait on the removal {#tenancy/FR-015/S5}

- **WHEN** an organization is finalized
- **THEN** the finalize returns once the organization's row is removed, and the
  removal is queued to run afterwards

### Requirement: `tenancy/FR-017` — a create checks and fills from one read of its parent

A create on a resource whose `tenant_content` declares `from` SHALL read its
parent row at most once. The ownership check, the organization fill
(`tenancy/FR-016`) and any validation that asks about the parent SHALL use
that read. The read SHALL be set by the server for that action alone: a
caller's context SHALL NOT supply it, and nothing SHALL keep it past the
action. What each check decides SHALL be unchanged.

#### Scenario: emitting a run event reads the run once {#tenancy/FR-017/S1}
- **WHEN** an event is emitted on a live run in the run's tenant's scope
- **THEN** the emit succeeds and `engine_runs` is queried once

#### Scenario: an event on another tenant's run is still refused {#tenancy/FR-017/S2}
- **WHEN** an event is emitted on a run in another tenant's scope
- **THEN** the emit is refused as forbidden and no event is stored

#### Scenario: an event on a terminal run is still refused {#tenancy/FR-017/S3}
- **WHEN** an event is emitted on a cancelled run
- **THEN** the emit is refused on `run_id` and no event is stored

#### Scenario: a caller's context cannot supply the parent {#tenancy/FR-017/S4}
- **WHEN** an event is emitted on another tenant's run with a context that claims the run belongs to the caller's tenant and is live
- **THEN** the emit is refused as forbidden and no event is stored

### Requirement: `tenancy/FR-016` — every row of an organization's content carries the organization, and the removal finds its own order

Each resource whose rows are an organization's content SHALL declare it on
the resource: the column that holds the organization, and either that the
removal deletes the rows or the reason they are kept. The column SHALL be an
attribute of the resource itself, not reached through a relationship, and
SHALL NOT be null.

A row whose organization follows from a parent row SHALL take it from that
parent when the row is created. The organization SHALL NOT be taken from the
caller's input for such a row.

The removal of `tenancy/FR-015` SHALL find its steps from these
declarations among the resources of the configured domains, and SHALL
delete a child before any parent whose foreign key the child's rows would
block. It SHALL name no resource of another context. A resource with a
column named `tenant_id`, `owner_ref` or `tenant_ref` and no declaration
SHALL fail the build.

The removal SHALL read each removed resource in bounded batches by an index,
never by a scan of the table per batch: a resource removed by its own
column SHALL have an index leading with that column and its id, and a
resource removed with its parent SHALL have an index leading with the
column that names the parent. A removed resource without one SHALL fail
the build.

#### Scenario: every content row carries its organization itself {#tenancy/FR-016/S1}
- **WHEN** every resource of the configured domains that declares tenant content is read
- **THEN** its declared column is an attribute of that resource and does not allow null
- **AND** no resource of those domains has a `tenant_id`, `owner_ref` or `tenant_ref` attribute without a declaration

#### Scenario: a child row takes its organization from its parent {#tenancy/FR-016/S2}
- **WHEN** a transcript event is recorded for a run of organization A without naming an organization
- **THEN** the event row holds organization A in its own column

#### Scenario: the removal's order comes from the declarations {#tenancy/FR-016/S3}
- **WHEN** the removal's steps are read
- **THEN** they are exactly the declared resources whose rows are deleted
- **AND** every child appears before each parent its foreign key would block
- **AND** the removal's source names no module outside `Axonn.Tenancy` and `Axonn.Resource`

#### Scenario: removing one organization leaves another's run children {#tenancy/FR-016/S4}
- **WHEN** organizations A and B each have a run with events, stages and a wall, and A's content is removed
- **THEN** none of A's run children exists
- **AND** B's run children are unchanged in number

#### Scenario: every removal batch is read by an index {#tenancy/FR-016/S5}
- **WHEN** the removal's steps are read with the database's indexes
- **THEN** each step's table has an index whose leading columns are its organization column and its id
- **AND** each resource removed with its parent has an index whose leading column names that parent

### Requirement: `tenancy/FR-018` — a trigger job does no work for a tenant that is not active

A job a tenant-scoped `AshOban` trigger enqueued SHALL re-read whether its
tenant is active when it runs. When the tenant is no longer active, the job
SHALL change nothing: an update or destroy trigger's record SHALL no longer
apply, and a generic action's job SHALL be cancelled. A read or action
outside a trigger job SHALL be unaffected.

#### Scenario: a sweep enqueued before suspension changes nothing {#tenancy/FR-018/S1}
- **WHEN** an expired open gate's `:expire` job is enqueued while its tenant is active, the tenant is suspended, and the job runs
- **THEN** the job is cancelled and the gate is still open

#### Scenario: a generic-action sweep is cancelled {#tenancy/FR-018/S2}
- **WHEN** a cut-short variant's `:cut_short` job runs after its tenant is suspended
- **THEN** the job is cancelled and the run is not continued

#### Scenario: an active tenant's sweep still runs {#tenancy/FR-018/S3}
- **WHEN** an expired open gate's `:expire` job runs while its tenant is active
- **THEN** the gate is expired

#### Scenario: a read outside a job is unaffected {#tenancy/FR-018/S4}
- **WHEN** an operator reads a suspended tenant's expired open gates with the trigger's read action
- **THEN** the gates are returned

### Requirement: `tenancy/FR-019` — a tenant job ends without retrying when its tenant cannot be served

A job that works on one tenant's data SHALL resolve its tenant from its own
arguments on every attempt. When the tenant does not exist, or is not
active, the job SHALL be cancelled rather than retried and SHALL change
nothing. A job that keeps a person's finished work, or tells them about it,
SHALL instead still run for a suspended tenant, and SHALL be cancelled only
when the tenant does not exist or is being offboarded.

A job cancelled because its tenant was suspended SHALL run again once the
tenant is resumed, unless its kind is declared not to resume (a periodic
sweep whose next pass covers it). It SHALL run once however often the
tenant is resumed afterwards, and once when the same work was queued again
during the suspension. An offboarding or removed tenant's cancelled job
SHALL never run again.

#### Scenario: a suspended tenant's held brief is not started {#tenancy/FR-019/S1}
- **WHEN** the job that starts a conversation's held brief runs after its tenant is suspended
- **THEN** the job is cancelled, not retried, and the brief is still held

#### Scenario: a suspended tenant's finished design is still kept {#tenancy/FR-019/S2}
- **WHEN** the job that keeps a completed design as an asset runs after its tenant is suspended
- **THEN** the design is stored as an asset of its project

#### Scenario: a job for a tenant that does not exist is cancelled {#tenancy/FR-019/S3}
- **WHEN** either job runs with a tenant id that names no tenant
- **THEN** the job is cancelled with the tenant not found

#### Scenario: a job a suspension cancelled runs once after the resume {#tenancy/FR-019/S4}
- **GIVEN** a tenant's job cancelled because the tenant was suspended
- **WHEN** the tenant is resumed, then suspended and resumed again
- **THEN** the job has run, and its work was done once

#### Scenario: an offboarded tenant's cancelled job is never run {#tenancy/FR-019/S5}
- **GIVEN** a tenant's job cancelled because the tenant was suspended
- **WHEN** the tenant is offboarded and the resumed-work pass runs for it
- **THEN** the pass is cancelled and the job stays cancelled

## Declared contract

Generated from the Ash DSL. Never hand-edited — change the resource and run
`mix openspec.ash.sync`.

<!-- ash-derived:start domain=Axonn.Tenancy -->

_Generated by `mix openspec.ash.sync` from the Ash DSL. Do not edit._

**Domain:** `Axonn.Tenancy`

### `Axonn.Tenancy.Tenant`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `capture_raw_stream_by_default?` | `Boolean` | no | yes | `false` |
| `created_by_id` | `UUID` | yes | yes | -- |
| `house?` | `Boolean` | no | yes | `false` |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `name` | `String` | no | yes | -- |
| `plan` | `Atom` | no | yes | `:free` |
| `plan_override` | `Atom` | yes | yes | -- |
| `plan_override_reason` | `String` | yes | yes | -- |
| `provision_claim_expires_at` | `UtcDatetimeUsec` | yes | no | -- |
| `state` | `Atom` | no | no | `:provisioning` |
| `state_changed_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `suspended_reason` | `String` | yes | yes | -- |
| `updated_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |

#### Identities

- `unique_house`: `house?`
- `unique_name`: `created_by_id`, `name`

#### Relationships

- `memberships` (`has_many`) -> `Axonn.Accounts.Membership`

#### Actions

- **`provision`** (`create`)
  - Creates the tenant row. It issues no DDL (`tenancy/FR-001`).  ⚠️ It runs inside a transaction: there are no tenant schemas (`openspec/adr/0003-two-planes-two-logical-databases.md`), so there is no second half to disagree with the row and no DDL that would need to run outside one.  A row that is inserted and then abandoned before `activate` is still possible, because the caller may die between the two. That is safe by construction -- an un-`active` tenant yields no scope -- and `Axonn.Tenancy.Workers.TenancyReconciler` sweeps it (017 `FR-052`). 
  - arg `created_by_id`: `UUID`, nullable yes
  - validate `Axonn.Tenancy.Validations.WithinFoundingBound`
  - change set_attribute(attribute: `:created_by_id`, value: arg(created_by_id))
  - change `Axonn.Tenancy.Changes.HoldProvisionClaim`
  - change `Axonn.Tenancy.Changes.SetStateChangedAt`
  - change `Axonn.Tenancy.Changes.EmitLifecycleTelemetry`(event: `:provisioned`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`provision_house`** (`create`)
  - Returns the house tenant, provisioning and activating it named "Axonn" (or "Axonn house" when an organization holds that name) when there is none (`tenancy/FR-009`). Idempotent under concurrency: the insert is an upsert on the partial unique index, so a second caller gets the first caller's row. 
  - change `Axonn.Tenancy.Changes.LockHouse`
  - change `Axonn.Tenancy.Changes.HouseName`
  - change set_attribute(attribute: `:house?`, value: `true`)
  - change `Axonn.Tenancy.Changes.SetStateChangedAt`
  - change `Axonn.Tenancy.Changes.ActivateHouse`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`discard_stranded`** (`destroy`)
  - Removes a `provisioning` row whose provisioning never finished (017 `FR-052`, `FR-055`).  ⚠️ **This is not offboarding and must never become a shortcut to it.** `:finalize_offboarding` withdraws memberships and de-identifies metering records, because it removes an organization people were working in. This one removes a row nobody ever reached: no members, nothing served, and nothing to de-identify.  What it exists for is `FR-052`'s first half. A provision that dies after its insert leaves a row that holds its name against everybody -- including the account that just tried to use it, which is told the name is taken by an organization that does not work and that nobody owns. Removing the row is what makes the name available again.  The guard is `Axonn.Tenancy.Validations.IsStranded`, on the action rather than in this paragraph. `FR-055` is that requirement, and this action's first version is the reason it was written. 
  - validate `Axonn.Tenancy.Validations.IsStranded`
  - change `Axonn.Tenancy.Changes.EmitLifecycleTelemetry`(event: `:discarded`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`finalize_offboarding`** (`destroy`)
  - Runs the lifecycle's `offboarded` step (each participant may refuse, and a refusal changes nothing), queues the purge of the tenant's content (`tenancy/FR-015`), and then destroys the row.  ⚠️ **There is no per-tenant schema to drop** (`tenancy/FR-001`, `openspec/adr/0003-two-planes-two-logical-databases.md`). Content goes through `Axonn.Tenancy.Workers.PurgeTenant` after commit. Metering, identity and authorization evidence outlives the tenant that generated it, which is what the three resource `placement_test.exs` files assert. 
  - change `Axonn.Tenancy.Changes.RunLifecycle`(step: `:offboarded`)
  - change `Axonn.Tenancy.Changes.QueuePurge`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`active`** (`read`)
  - Only tenants whose store is ready to serve (FR-005b).
  - filter `state == :active`
- **`read`** (`read`, primary)
  - The caller's own tenant row, and no other. This resource defines tenants, so the scope it is read under is the only row it may return. 
- **`activate`** (`update`)
  - Marks the store ready to serve. Only from `provisioning` (FR-023d).
  - change `AshStateMachine.BuiltinChanges.TransitionState`(target: `:active`)
  - change `Axonn.Tenancy.Changes.SetStateChangedAt`
  - change `Axonn.Tenancy.Changes.EmitLifecycleTelemetry`(event: `:activated`)
  - change `Axonn.Tenancy.Changes.BroadcastStateChange`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`clear_plan_override`** (`update`)
  - Removes the operator's override; the plan follows the subscription again, or is free without one (`tenancy/FR-010/S2`). 
  - arg `reason`: `String`, nullable yes
  - validate `Axonn.Tenancy.Validations.NotHouse`
  - change set_attribute(attribute: `:plan_override`, value: `nil`)
  - change set_attribute(attribute: `:plan_override_reason`, value: `nil`)
  - change `Axonn.Tenancy.Changes.DerivePlan`
  - change `Axonn.Tenancy.Changes.RunLifecycle`(step: `:plan_changed`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`derive_plan`** (`update`)
  - Sets the plan from the override, else the live subscription, else free (`tenancy/FR-010`, `billing/FR-006`), and re-derives every environment the account owns, as `:set_plan` does. Called by the subscription actions in their own transaction. 
  - change `Axonn.Tenancy.Changes.DerivePlan`
  - change `Axonn.Tenancy.Changes.RunLifecycle`(step: `:plan_changed`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`offboard`** (`update`)
  - Begins teardown. The store still exists until `finalize_offboarding`. An operator gives a reason and types the tenant's name; the system actor needs neither (`admin-console/FR-008`). 
  - arg `confirm_name`: `String`, nullable yes
  - arg `reason`: `String`, nullable yes
  - validate `Axonn.Tenancy.Validations.NotHouse`
  - validate `Axonn.Tenancy.Validations.OperatorReason`
  - validate `Axonn.Tenancy.Validations.ConfirmsName`
  - change `Axonn.Resource.Changes.RequireState`(state: `[:active, :suspended]`)
  - change `AshStateMachine.BuiltinChanges.TransitionState`(target: `:offboarding`)
  - change `Axonn.Tenancy.Changes.SetStateChangedAt`
  - change `Axonn.Tenancy.Changes.EmitLifecycleTelemetry`(event: `:offboarding`)
  - change `Axonn.Tenancy.Changes.BroadcastStateChange`
  - change `Axonn.Tenancy.Changes.RunLifecycle`(step: `:offboarding`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`override_plan`** (`update`)
  - An operator fixes the plan regardless of the subscription, with a reason shown wherever the plan is (`tenancy/FR-010/S1`). 
  - arg `plan`: `Atom`, nullable no
  - arg `reason`: `String`, nullable no
  - validate `Axonn.Tenancy.Validations.NotHouse`
  - change set_attribute(attribute: `:plan_override`, value: arg(plan))
  - change set_attribute(attribute: `:plan_override_reason`, value: arg(reason))
  - change `Axonn.Tenancy.Changes.DerivePlan`
  - change `Axonn.Tenancy.Changes.RunLifecycle`(step: `:plan_changed`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`rename`** (`update`)
  - Renames the organization from its settings (`accounts/FR-016`, `studio/FR-026`). Any member may; the name follows `Axonn.Tenancy.TenantName` and stays unique per founder. 
  - change `Axonn.Resource.Changes.ReportTenant`
- **`resume`** (`update`)
  - Returns a suspended tenant to service. An operator gives a reason, which the audit records; the system actor needs none (`tenancy/FR-011`). 
  - arg `reason`: `String`, nullable yes
  - validate `Axonn.Tenancy.Validations.NotHouse`
  - validate `Axonn.Tenancy.Validations.OperatorReason`
  - change `AshStateMachine.BuiltinChanges.TransitionState`(target: `:active`)
  - change set_attribute(attribute: `:suspended_reason`, value: `nil`)
  - change `Axonn.Tenancy.Changes.SetStateChangedAt`
  - change `Axonn.Tenancy.Changes.EmitLifecycleTelemetry`(event: `:resumed`)
  - change `Axonn.Tenancy.Changes.BroadcastStateChange`
  - change `Axonn.Tenancy.Changes.QueueResumedJobs`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`set_plan`** (`update`)
  - Moves the account onto a plan, and re-derives the availability of every environment it owns in the same transaction.  A plan change that left the account's environments running on the old terms would have changed nothing that matters, so the fan-out is part of the action rather than a follow-up somebody remembers. It stops no sandbox: a downgraded account's production sandbox becomes on-demand and is then stopped by the ordinary idle sweep, when it is idle, on the ordinary terms. 
  - arg `plan`: `Atom`, nullable no
  - validate `Axonn.Tenancy.Validations.NotHouse`
  - change set_attribute(attribute: `:plan`, value: arg(plan))
  - change `Axonn.Tenancy.Changes.RunLifecycle`(step: `:plan_changed`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`suspend`** (`update`)
  - Stops the tenant being served. Broadcasts so open connections and queued work learn about it, not only subsequent requests (FR-005b). 
  - arg `reason`: `String`, nullable no
  - validate `Axonn.Tenancy.Validations.NotHouse`
  - change `AshStateMachine.BuiltinChanges.TransitionState`(target: `:suspended`)
  - change set_attribute(attribute: `:suspended_reason`, value: arg(reason))
  - change `Axonn.Tenancy.Changes.SetStateChangedAt`
  - change `Axonn.Tenancy.Changes.EmitLifecycleTelemetry`(event: `:suspended`)
  - change `Axonn.Tenancy.Changes.BroadcastStateChange`
  - change `Axonn.Resource.Changes.ReportTenant`

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `Axonn.Resource.Changes.Audit`
- change `Axonn.Tenancy.Changes.NormalizeName`
- validate `Axonn.Tenancy.Validations.NameIsWellFormed`
- prepare build(ensure_selected: `[ok: :state]`)

#### Policies

```
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  action in [:override_plan, :clear_plan_override, :suspend, :offboard] and actor is an enabled operator
Then:
  forbid_unless: actor confirmed a second factor in the last 10 minutes
  authorize_if: always true
  
When:
  actor is an enabled operator
Then:
  authorize_if: always true
  
When:
  action == :rename
Then:
  authorize_if: exists(memberships, user_id == {:_actor, :id})
  
When:
  action.type in [:create, :update, :destroy]
Then:
  authorize_if: actor.platform_admin? == true
  
When:
  action.type == :read
Then:
  authorize_if: id == {:_context, :tenant_id}
```

<!-- ash-derived:end -->
