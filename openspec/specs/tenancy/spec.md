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

An account whose plan has never been set SHALL be on the free plan. There is no
unclassified state: a plan the platform cannot determine is one it must be safe
to be wrong about, and free is the value whose consequences are bounded.

#### Scenario: A new account is on the free plan
- **WHEN** a tenant is created
- **THEN** its plan is free

#### Scenario: A tenant cannot change its own plan
- **WHEN** a tenant actor attempts to set a plan through any action available to it
- **THEN** the attempt is refused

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

### Requirement: `tenancy/FR-007` — a tenant shares its chosen designs by default, and any member can stop it

A tenant SHALL carry a gallery-sharing switch that is on for every tenant, including tenants that existed before it. Any member of the tenant SHALL be able to turn it on or off, and the change SHALL record which member made it and when.

This is the only write to the tenant row that a non-admin may make (`tenancy/FR-006`). It SHALL change nothing but the switch and its record: the action accepts no other input, and a member of one tenant SHALL NOT be able to change another tenant's switch.

⚠️ **Why on by default.** The owner decided it on 2026-09-23: the gallery is fed by what people choose unless they say no. `studio/FR-238` is what makes the default honest. The switch and what it shares are shown on the settings page and on every design it shares.

#### Scenario: a member turns sharing off {#tenancy/FR-007/S1}

- **WHEN** a member of a tenant turns gallery sharing off
- **THEN** the switch is off, and the tenant records that member and the time
- **AND** no other column of the tenant row changed

#### Scenario: a member of another tenant cannot {#tenancy/FR-007/S2}

- **WHEN** a member of tenant A calls the sharing action on tenant B
- **THEN** it is refused and tenant B is unchanged

#### Scenario: existing tenants start sharing {#tenancy/FR-007/S3}

- **WHEN** the migration runs over existing tenants
- **THEN** every tenant's switch is on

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
| `gallery_sharing_changed_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `gallery_sharing_changed_by_user_id` | `UUID` | yes | yes | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `name` | `String` | no | yes | -- |
| `plan` | `Atom` | no | yes | `:free` |
| `provision_claim_expires_at` | `UtcDatetimeUsec` | yes | no | -- |
| `share_designs_to_gallery?` | `Boolean` | no | yes | `true` |
| `state` | `Atom` | no | no | `:provisioning` |
| `state_changed_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `suspended_reason` | `String` | yes | yes | -- |
| `updated_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |

#### Identities

- `unique_name`: `name`

#### Actions

- **`provision`** (`create`)
  - Creates the tenant row. It issues no DDL (`tenancy/FR-001`).  ⚠️ **This used to create a PostgreSQL schema too**, and it carried `transaction?: false` because of it (research R3): `CREATE SCHEMA` was followed by a migration runner, and a tenant migration may carry `@disable_ddl_transaction`, which cannot run inside an enclosing transaction. The cost was that provisioning was not atomic -- a failure could leave a schema with no `active` tenant, or a row whose schema was never finished. There are no tenant schemas (`openspec/adr/0003-two-planes-two-logical-databases.md`), so there is no second half to disagree with the row and no reason to stay outside a transaction.  A row that is inserted and then abandoned before `activate` is still possible, because the caller may die between the two. That is safe by construction -- an un-`active` tenant yields no scope -- and `Axonn.Workers.TenancyReconciler` sweeps it (017 `FR-052`). 
  - arg `created_by_id`: `UUID`, nullable yes
  - validate `Axonn.Tenancy.Validations.WithinFoundingBound`
  - change set_attribute(attribute: `:created_by_id`, value: arg(created_by_id))
  - change `Axonn.Tenancy.Changes.HoldProvisionClaim`
  - change `Axonn.Tenancy.Changes.SetStateChangedAt`
  - change `Axonn.Tenancy.Changes.EmitLifecycleTelemetry`(event: `:provisioned`)
- **`discard_stranded`** (`destroy`)
  - Removes a `provisioning` row whose provisioning never finished (017 `FR-052`, `FR-055`).  ⚠️ **This is not offboarding and must never become a shortcut to it.** `:finalize_offboarding` withdraws memberships and de-identifies metering records, because it removes an organization people were working in. This one removes a row nobody ever reached: no members, nothing served, and nothing to de-identify.  What it exists for is `FR-052`'s first half. A provision that dies after its insert leaves a row that holds its name against everybody -- including the account that just tried to use it, which is told the name is taken by an organization that does not work and that nobody owns. Removing the row is what makes the name available again.  ⚠️ **It used to drop a half-built schema too**, added by `FR-052`'s amendment because the likeliest failure was the migration run that followed `CREATE SCHEMA`. `tenancy/FR-001` removed both the schema and that failure mode (`openspec/adr/0003-two-planes-two-logical-databases.md`), so a stranded row now really is a row and nothing else.  The guard is `Axonn.Tenancy.Validations.IsStranded`, on the action rather than in this paragraph. `FR-055` is that requirement, and this action's first version is the reason it was written. 
  - validate `Axonn.Tenancy.Validations.IsStranded`
  - change `Axonn.Tenancy.Changes.EmitLifecycleTelemetry`(event: `:discarded`)
- **`finalize_offboarding`** (`destroy`)
  - Withdraws every membership, de-identifies the tenant's metering records, and then destroys the row.  ⚠️ **This action used to end in `DROP SCHEMA … CASCADE`, and `tenancy/FR-001` is why it no longer does.** There is no per-tenant schema to drop (`openspec/adr/0003-two-planes-two-logical-databases.md`), so offboarding is a **scrub, not a delete**: the two changes below were always the substance of it, and they are now the whole of it. Metering, identity and authorization evidence outlives the tenant that generated it, which is what the three resource `placement_test.exs` files assert and what the drop was in tension with. 
  - change `Axonn.Accounts.Changes.WithdrawTenantMemberships`
  - change `Axonn.Metering.Changes.DeidentifyTenantRecords`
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
- **`offboard`** (`update`)
  - Begins teardown. The store still exists until `finalize_offboarding`.
  - change `AshStateMachine.BuiltinChanges.TransitionState`(target: `:offboarding`)
  - change `Axonn.Tenancy.Changes.SetStateChangedAt`
  - change `Axonn.Tenancy.Changes.EmitLifecycleTelemetry`(event: `:offboarding`)
  - change `Axonn.Tenancy.Changes.BroadcastStateChange`
- **`resume`** (`update`)
  - Returns a suspended tenant to service.
  - change `AshStateMachine.BuiltinChanges.TransitionState`(target: `:active`)
  - change set_attribute(attribute: `:suspended_reason`, value: `nil`)
  - change `Axonn.Tenancy.Changes.SetStateChangedAt`
  - change `Axonn.Tenancy.Changes.EmitLifecycleTelemetry`(event: `:resumed`)
  - change `Axonn.Tenancy.Changes.BroadcastStateChange`
- **`set_gallery_sharing`** (`update`)
  - Turns the tenant's gallery sharing on or off (`tenancy/FR-007`) and records which member did it and when. The only tenant write a member may make; it accepts no attribute, and it hides or shows the tenant's contributions on the next gallery read. 
  - arg `enabled`: `Boolean`, nullable no
  - change atomic(attribute: `:share_designs_to_gallery?`, expr: arg(enabled), cast_atomic?: `true`)
  - change set_attribute(attribute: `:gallery_sharing_changed_at`, value: _opaque (function)_)
  - change `Axonn.Tenancy.Changes.RecordGallerySharingActor`
  - change after_action(callback: _opaque (function)_, prepend?: `false`)
- **`set_plan`** (`update`)
  - Moves the account onto a plan, and re-derives the availability of every environment it owns in the same transaction.  A plan change that left the account's environments running on the old terms would have changed nothing that matters, so the fan-out is part of the action rather than a follow-up somebody remembers. It stops no sandbox: a downgraded account's production sandbox becomes on-demand and is then stopped by the ordinary idle sweep, when it is idle, on the ordinary terms. 
  - arg `plan`: `Atom`, nullable no
  - change set_attribute(attribute: `:plan`, value: arg(plan))
  - change `Axonn.Tenancy.Changes.RederiveEnvironmentAvailability`
- **`suspend`** (`update`)
  - Stops the tenant being served. Broadcasts so open connections and queued work learn about it, not only subsequent requests (FR-005b). 
  - arg `reason`: `String`, nullable no
  - change `AshStateMachine.BuiltinChanges.TransitionState`(target: `:suspended`)
  - change set_attribute(attribute: `:suspended_reason`, value: arg(reason))
  - change `Axonn.Tenancy.Changes.SetStateChangedAt`
  - change `Axonn.Tenancy.Changes.EmitLifecycleTelemetry`(event: `:suspended`)
  - change `Axonn.Tenancy.Changes.BroadcastStateChange`

#### Resource-level changes

Applied to every action of the matching type, not to one action.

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
  action == :set_gallery_sharing
Then:
  authorize_if: id == {:_context, :tenant_id}
  
When:
  action.type in [:create, :update, :destroy]
Then:
  authorize_if: actor.platform_admin? == true
  authorize_if: action == :set_gallery_sharing
  
When:
  action.type == :read
Then:
  authorize_if: id == {:_context, :tenant_id}
```

<!-- ash-derived:end -->
