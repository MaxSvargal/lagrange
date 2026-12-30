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
     the changes that need them. -->

### Requirement: `tenancy/FR-021` — An account SHALL carry a plan, set by the platform and never by the tenant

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

#### Scenario: A new account is on the free plan {#tenancy/FR-021/S1}
- **WHEN** a tenant is created
- **THEN** its plan is free

#### Scenario: A tenant cannot change its own plan {#tenancy/FR-021/S2}
- **WHEN** a tenant actor attempts to set a plan through any action available to it
- **THEN** the attempt is refused

#### Scenario: A confirmed subscription sets the plan {#tenancy/FR-021/S3}
- **WHEN** the provider's confirmation of an active subscription to a paid plan is applied for a tenant with no override
- **THEN** the tenant's plan is paid

### Requirement: `tenancy/FR-022` — Changing an account's plan SHALL take effect on its environments

A plan change that leaves the account's environments running on the old terms
has changed nothing that matters. Every environment belonging to the account
SHALL have its availability re-derived as part of the change.

#### Scenario: An upgrade stops production environments being stopped {#tenancy/FR-022/S1}
- **WHEN** an account with a production environment moves from the free plan to a paid one
- **THEN** that environment's availability mode is always-running

#### Scenario: A downgrade makes production environments stoppable {#tenancy/FR-022/S2}
- **WHEN** an account with a production environment moves from a paid plan to the free one
- **THEN** that environment's availability mode is on-demand
- **AND** it becomes eligible for the idle sweep

#### Scenario: A plan change leaves non-production environments alone {#tenancy/FR-022/S3}
- **WHEN** an account's plan changes in either direction
- **THEN** the availability mode of its development and staging environments is unchanged

#### Scenario: A plan change does not disturb a running sandbox directly {#tenancy/FR-022/S4}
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

The platform SHALL hold at most one house tenant. It SHALL be created by the first operator command that needs it, and creating it again SHALL return the existing one rather than create a second. No database migration or deploy step SHALL create it, so a freshly migrated database still holds no organization (`axonn-deployment/FR-005`).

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

The reason: a name is how a member tells their own organizations apart.
Nothing routes, bills or authorizes by an organization's name.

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
invitations, admissions and client errors.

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
removal deletes the rows, the reason they are kept, or that the product
offboards them (`tenancy/FR-035`). The column SHALL be an attribute of the
resource itself, not reached through a relationship, and SHALL NOT be null.

A row whose organization follows from a parent row SHALL take it from that
parent when the row is created. The organization SHALL NOT be taken from the
caller's input for such a row.

The removal of `tenancy/FR-015` SHALL find its steps from these
declarations among the resources of the configured domains, leaving out a
resource the product offboards, and SHALL delete a child before any parent
whose foreign key the child's rows would block. It SHALL name no resource
of another context. A resource with a column named `tenant_id`, `owner_ref`
or `tenant_ref` and no declaration SHALL fail the build; in a product the
build is the product's suite, through `tenancy/FR-036`.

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
- **AND** the removal's source names no module outside `Lagrange.Tenancy` and `Lagrange.Resource`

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

### Requirement: `tenancy/FR-023` — every resource bound from a library template declares its isolation in the binding

Every resource the platform defines by binding a library's resource
template SHALL declare its tenant isolation in its own module, through an
option the template provides. No binding SHALL rewrite the library's
macro expansion to add one. A resource that forbids every actor SHALL
declare its isolation by check, with the reason, rather than declaring
nothing.

#### Scenario: the sandbox credential declares its isolation {#tenancy/FR-023/S1}
- **WHEN** the isolation census lists the Hosting resources
- **THEN** the sandbox credential declares isolation by check with a reason, and no Hosting resource is in the set with no isolation declared

#### Scenario: declaring changes no outcome {#tenancy/FR-023/S2}
- **WHEN** every actor kind reads, creates and updates a sandbox credential, a project, an environment and an operation record, before and after the bindings change
- **THEN** every authorization outcome is the same

### Requirement: `tenancy/FR-020` — a fair fetch reads at most its demand per tenant

A queue fetch (`Lagrange.Tenancy.FairEngine`) SHALL keep its order, every
tenant's first job, then every second, each tenant's own by priority, then
schedule, then id, while ranking at most as many of one tenant's available
jobs as the fetch asks for, so its cost follows the number of tenants
waiting rather than the backlog.

#### Scenario: a deep backlog does not hold another tenant back {#tenancy/FR-020/S1}
- **WHEN** one tenant has 50 available jobs in a queue, another has 1, and a fetch asks for 2
- **THEN** it takes one job of each

#### Scenario: within a tenant, priority still orders the jobs {#tenancy/FR-020/S2}
- **WHEN** one tenant has jobs of priority 3 and 0 and a fetch asks for 1
- **THEN** it takes the priority 0 job

### Requirement: `tenancy/FR-024` — an organization is never reachable without its founder as a member

Creating an organization SHALL provision it, grant the founder membership and
then activate it. An organization that is not fully provisioned SHALL never
be activated or served from.

#### Scenario: creation writes both rows and the founder can bind {#tenancy/FR-024/S1}
- **WHEN** an account creates an organization
- **THEN** the organization and the account's membership exist, linked, and the organization is active

#### Scenario: a half-provisioned organization is never served {#tenancy/FR-024/S2}
- **WHEN** provisioning fails partway
- **THEN** the organization is not activated

### Requirement: `tenancy/FR-025` — concurrent and duplicate creation is safe

A second submission by the same account SHALL return the first organization,
and a race for one name SHALL leave exactly one organization, with every
caller told the truth and nothing partial surviving.

#### Scenario: a re-submission returns the first organization {#tenancy/FR-025/S1}
- **WHEN** one account submits the same name twice
- **THEN** the second submission returns the first organization

#### Scenario: a same-name race leaves one organization {#tenancy/FR-025/S2}
- **WHEN** callers race for one name
- **THEN** one organization results and nothing partial survives

### Requirement: `tenancy/FR-026` — every creation outcome emits exactly one event

Each terminal outcome of an organization creation, exceptions included,
SHALL emit exactly one event: `created`, `refused` with its reason, or
`failed`. A re-submission SHALL not count as a second creation.

#### Scenario: a founding emits created once {#tenancy/FR-026/S1}
- **WHEN** an organization is founded and the same name is submitted again
- **THEN** one `created` event is emitted

#### Scenario: a refusal emits refused with its reason {#tenancy/FR-026/S2}
- **WHEN** a creation is refused
- **THEN** one `refused` event carries the reason

#### Scenario: an infrastructure failure emits failed {#tenancy/FR-026/S3}
- **WHEN** a creation fails on infrastructure
- **THEN** one `failed` event is emitted, not a refusal

### Requirement: `tenancy/FR-027` — one account founds at most five organizations

An account SHALL found at most 5 organizations that occupy a slot. The bound
SHALL hold on the provisioning action itself and not only in its callers, the
count SHALL fail closed, and a concurrent overshoot is accepted. Organizations
the account is invited into SHALL not count.

#### Scenario: the account is refused past the bound {#tenancy/FR-027/S1}
- **WHEN** an account at the bound creates another organization
- **THEN** it is refused and nothing is created

#### Scenario: the bound holds on the provisioning action {#tenancy/FR-027/S2}
- **WHEN** the provisioning action is called directly for an account at the bound
- **THEN** it is refused

#### Scenario: an invitation does not consume the bound {#tenancy/FR-027/S3}
- **WHEN** an account is invited into organizations
- **THEN** its allowance to found organizations is unchanged

### Requirement: `tenancy/FR-028` — a stranded organization is decided from recorded state

A failed creation SHALL leave the name available and the row visible to a
reconciler that runs. Stranded SHALL be decided from recorded state, not from
elapsed time, by one predicate, and a provision still running SHALL not be
mistaken for wreckage.

#### Scenario: the name comes free for the account that stranded it {#tenancy/FR-028/S1}
- **WHEN** an account's creation died partway and it submits the name again
- **THEN** the name is available to it

#### Scenario: a live provision is not wreckage {#tenancy/FR-028/S2}
- **WHEN** a provision is still running
- **THEN** it is not treated as stranded

#### Scenario: reconciliation names the condition it tests {#tenancy/FR-028/S3}
- **WHEN** reconciliation decides an organization is stranded
- **THEN** it does so by the recorded condition, not by a proxy for it

### Requirement: `tenancy/FR-029` — an organization name is bounded and printable

A name SHALL be bounded in length, SHALL have no Cc, Cf, Zl or Zp characters
and SHALL not be whitespace alone. Invalid UTF-8 SHALL be refused, not raised.

#### Scenario: a name past the length bound is refused {#tenancy/FR-029/S1}
- **WHEN** a name longer than the bound is submitted
- **THEN** it is refused and nothing is stored

#### Scenario: control and formatting characters are refused {#tenancy/FR-029/S2}
- **WHEN** a name holds a control or formatting character
- **THEN** it is refused before it reaches the database

#### Scenario: whitespace alone is not a name {#tenancy/FR-029/S3}
- **WHEN** a name is only whitespace
- **THEN** it is refused

#### Scenario: invalid UTF-8 is a refusal {#tenancy/FR-029/S4}
- **WHEN** a name is not valid UTF-8
- **THEN** it is refused rather than raised

### Requirement: `tenancy/FR-030` — discarding a stranded organization never crosses accounts

The action that discards a stranded organization SHALL refuse an actor from
another account on the action itself, SHALL record who discarded it, and
SHALL keep the platform reconciler's own actor.

#### Scenario: another account's actor is refused {#tenancy/FR-030/S1}
- **WHEN** an actor from another account discards a stranded organization
- **THEN** the action refuses and the row stays

#### Scenario: the discard records who did it {#tenancy/FR-030/S2}
- **WHEN** a discard goes through
- **THEN** it records the actor who caused it

### Requirement: `tenancy/FR-031` — an organization's data exports to one archive

The platform SHALL export an organization's content, read from the same
declarations as the purge, to one archive with a JSONL file per resource,
its stored objects and a manifest, SHALL deliver it by a signed link that
expires and is scoped to that archive, and SHALL never include an
attribute Ash marks sensitive. At most one export per organization SHALL
run at a time, and owner requests SHALL be rate-limited.

#### Scenario: every purged resource is exported {#tenancy/FR-031/S1}
- **WHEN** an organization with rows in every tenant resource is exported
- **THEN** the archive has one JSONL file per resource the purge removes, and the manifest's counts match the rows

#### Scenario: secrets stay out {#tenancy/FR-031/S2}
- **WHEN** a resource has an attribute marked `sensitive?: true`
- **THEN** no line of its JSONL file has that attribute

#### Scenario: a missing object does not fail the export {#tenancy/FR-031/S3}
- **WHEN** a stored object the rows reference is absent from storage
- **THEN** the export finishes and the manifest lists the object under `missing_objects`

#### Scenario: a retried export resumes {#tenancy/FR-031/S4}
- **WHEN** the job fails after two resources and is retried
- **THEN** it continues from the third and the archive has each resource once

#### Scenario: a second request is refused {#tenancy/FR-031/S5}
- **WHEN** the owner requests an export while one runs, or within 24 hours of the last
- **THEN** the request is refused naming the running export or the next allowed time

### Requirement: `tenancy/FR-032` — the purge waits for the export

When an organization is offboarded, the platform SHALL export it before
the purge removes its rows, and the purge SHALL wait until the export has
finished or its failure is recorded.

#### Scenario: the purge waits {#tenancy/FR-032/S1}
- **WHEN** the purge's first pass starts while the pre-purge export runs
- **THEN** it snoozes and removes nothing until the export finishes

#### Scenario: a failed export does not block forever {#tenancy/FR-032/S2}
- **WHEN** the export fails past its attempts
- **THEN** the failure is recorded, operators are alerted, and the purge runs

### Requirement: `tenancy/FR-033` — every tenant resource declares its export treatment

A resource that declares `tenant_content` SHALL be exported, SHALL declare
`export false` with a reason, or SHALL declare that the product offboards
it with a reason (`tenancy/FR-035`); a skip without a reason SHALL fail
compilation.

#### Scenario: a skip without a reason fails {#tenancy/FR-033/S1}
- **WHEN** a resource declares `export false` with no reason
- **THEN** compilation fails naming the resource

### Requirement: `tenancy/FR-037` — a reference is declared by role, not hand-written

A resource with a `record_reference` section SHALL gain, per `reference` entity, a kind attribute `<role>_type` and an id attribute `<role>_id` and an index over the pair, and per `kind_reference` entity, only `<role>_kind`. A resource with no section SHALL be unchanged.

#### Scenario: a reference adds a pair {#tenancy/FR-037/S1}
- **GIVEN** a resource with `reference :owner`
- **WHEN** its attributes are read
- **THEN** it holds `owner_type` as a string and `owner_id` as a uuid, and no `owner_kind`

#### Scenario: a kind reference adds one attribute {#tenancy/FR-037/S2}
- **GIVEN** a resource with `kind_reference :owner`
- **WHEN** its attributes are read
- **THEN** it holds `owner_kind` and neither `owner_type` nor `owner_id`

### Requirement: `tenancy/FR-038` — a kind is one the registry knows

A write that sets a reference's kind to a value `Registry.kinds/0` does not list SHALL be refused with an error on the kind's attribute.

#### Scenario: an unknown kind {#tenancy/FR-038/S1}
- **GIVEN** a registry listing `"customer"` and a create with `owner_type: "invoice"`
- **WHEN** the create runs
- **THEN** it fails with an error on `owner_type`

#### Scenario: a known kind {#tenancy/FR-038/S2}
- **GIVEN** the same registry and a create with `owner_type: "customer"`
- **WHEN** the create runs
- **THEN** it succeeds

### Requirement: `tenancy/FR-039` — a reference opens only inside its company and rights

`Lagrange.Resource.Reference.resolve/3` SHALL read the target with the given actor and tenant. A target of another tenant, a target the actor may not read, a deleted target and an unregistered kind SHALL each give `{:error, :not_found}`, with one result for all four.

#### Scenario: a target in the tenant {#tenancy/FR-039/S1}
- **GIVEN** a customer in tenant A and an actor of tenant A who may read customers
- **WHEN** the reference is resolved with tenant A
- **THEN** it returns `{:ok, customer}`

#### Scenario: four refusals look alike {#tenancy/FR-039/S2}
- **GIVEN** a customer of tenant A, an actor of tenant B, an actor of tenant A who may not read customers, a deleted customer, and the kind `"ghost"` in no registry
- **WHEN** each is resolved
- **THEN** all four return `{:error, :not_found}` and none returns a different error

### Requirement: `tenancy/FR-035` - declaring tenant content commits a product to the platform's export and removal, unless it offboards the resource itself

A resource that declares `tenant_content` with no `offboarding` option, or
with `offboarding :platform`, SHALL be part of its organization's export
(`tenancy/FR-031`, unless it declares `export false` with a reason) and of
the removal of `tenancy/FR-015`, whether or not it also declares attribute
multitenancy. A resource that declares `offboarding :product` SHALL be in
neither the platform's export nor its removal, and SHALL keep the row policy
its key derives (`platform/FR-078`) and the fill of its organization from
its parent. `offboarding :product` SHALL carry an `offboarding_reason`, and
SHALL NOT be combined with `kept`, `removed_with`, `export` or
`export_reason`; either SHALL fail compilation naming the resource.
Attribute multitenancy alone SHALL NOT make a resource part of the export
or the removal.

#### Scenario: declared content leaves with its organization {#tenancy/FR-035/S1}
- **GIVEN** organizations A and B with rows of a resource that declares `tenant_content` and attribute multitenancy
- **WHEN** A's export is built and then A's content is removed
- **THEN** the export holds A's rows of that resource and none of B's
- **AND** none of A's rows remains and B's rows are unchanged in number

#### Scenario: content the product offboards stays out of the platform's offboarding {#tenancy/FR-035/S2}
- **GIVEN** rows of organization A of a resource that declares `offboarding :product`
- **WHEN** A's export is built and then A's content is removed
- **THEN** the export holds no row of that resource and A's rows of it remain
- **AND** the resource still carries the derived row policy

#### Scenario: offboarding by the product without a reason fails {#tenancy/FR-035/S3}
- **WHEN** a resource declares `offboarding :product` with no `offboarding_reason`
- **THEN** compilation fails naming the resource and `offboarding_reason`

#### Scenario: offboarding by the product beside a platform treatment fails {#tenancy/FR-035/S4}
- **WHEN** a resource declares `offboarding :product` together with `kept`, or together with `export false`
- **THEN** compilation fails naming the resource and both options

### Requirement: `tenancy/FR-036` - a product's suite holds its tenant resources to the declaration

The test kit SHALL give a product one assertion over the resources of its
configured domains. It SHALL fail, naming each resource, when a resource
has an attribute named `tenant_id`, `owner_ref` or `tenant_ref`, or
declares attribute multitenancy, and declares no `tenant_content`. It SHALL
fail when a resource declares `offboarding :product` and no lifecycle
participant of the product implements `purge/1`. It SHALL pass when every
such resource declares `tenant_content` and every product-offboarded
resource has a participant to remove it.

#### Scenario: an undeclared tenant resource fails the product's suite {#tenancy/FR-036/S1}
- **GIVEN** a domain with a resource on attribute multitenancy and no `tenant_content`
- **WHEN** the assertion runs over that domain
- **THEN** it fails, naming the resource and the attribute

#### Scenario: product offboarding with no participant to remove it fails {#tenancy/FR-036/S2}
- **GIVEN** a domain with a resource that declares `offboarding :product`, and no lifecycle participant implementing `purge/1`
- **WHEN** the assertion runs over that domain
- **THEN** it fails, naming the resource

#### Scenario: a fully declared product passes {#tenancy/FR-036/S3}
- **GIVEN** a domain whose tenant resources each declare `tenant_content`, one of them `offboarding :product`, and a participant implementing `purge/1`
- **WHEN** the assertion runs over that domain
- **THEN** it passes

## Declared contract

The declared contract is in [`contract.md`](contract.md), generated by `mix openspec.ash.sync` from the Ash DSL.
