# tenancy Specification

## Purpose
Tenant identity, state and isolation — the contract every other capability
builds on, and the scope that must be passed explicitly rather than inherited.
The structure lives in `Axonn.Tenancy` and is derived by
`mix openspec.ash.sync`; this prose carries only what the DSL cannot say.

## Requirements

<!-- Deliberately empty. This capability was seeded by
     `seed-every-capability-spec` so that `mix openspec.ash.sync --check`
     grades it, not because a requirement was waiting to be written. Prose here
     carries only what the DSL cannot express; anything restating a declared
     attribute, constraint, identity, action, policy or state is a defect under
     Principle III rather than coverage. Requirements arrive with the changes
     that need them.

     ⚠️ This costs a validator ERROR, and the ERROR is accepted rather than
     answered. `openspec validate tenancy --type spec` reports
     `[ERROR] requirements: Spec must have at least one requirement`, on every
     run, and will keep reporting it until a change has an actual requirement to
     put here. The validator's rule assumes prose is where a capability is
     described; in this repo the `ash-derived` region below is, and Principle
     III forbids restating it. Writing a placeholder requirement to clear the
     ERROR would be exactly the defect the paragraph above names.

     So: do not "fix" this by inventing a requirement, and do not delete the
     capability -- `mix openspec.ash.sync --check` gates `Axonn.Tenancy` only
     because this file exists. Any repo-wide `openspec validate` gate must
     exempt `spec/tenancy` by name, with this comment as the reason. Recorded
     2026-09-11 by `drain-the-unarchived-backlog` task 2.5. -->

### Requirement: A tenant's rollout row SHALL only retry from failure

A tenant's rollout state is `:pending`, `:applied` or `:failed`. Returning a row
to `:pending` for another attempt SHALL be legal only from `:failed`.

The action already says so, in its description. Nothing enforces it, and the
consequence is specific: a row reset from `:applied` queues a tenant whose
migration already committed to migrate again.

#### Scenario: An applied row cannot be reset for retry

- **WHEN** a rollout row in `:applied` is reset for retry
- **THEN** the write is refused
- **AND** the tenant is not re-enqueued

#### Scenario: A failed row still resets for retry

- **WHEN** a rollout row in `:failed` is reset for retry
- **THEN** the write succeeds
- **AND** the row returns to `:pending` with its attempt count intact

#### Scenario: Recording an outcome is legal only before one is recorded

- **WHEN** a row that already carries an outcome is marked applied or failed
- **THEN** the write is refused
- **AND** the recorded failure reason is not overwritten

### Requirement: A schema rollout's progression SHALL be declared

A rollout SHALL be `:pending`, `:in_progress`, `:completed` or
`:completed_with_failures`. It SHALL move forward only.

`:pending` is declared and has no transition out of it, for the same reason and
in the same shape as a domain registration's — see the requirement below.

#### Scenario: A completed rollout does not return to in-progress

- **WHEN** a rollout in either completed state is started
- **THEN** the write is refused

#### Scenario: A rollout reaches exactly one completed state

- **WHEN** a rollout finishes
- **THEN** it settles in `:completed` or `:completed_with_failures`
- **AND** neither is reachable from the other

### Requirement: A rollout's pending state SHALL be declared even though nothing produces it

`:pending` SHALL be the declared initial state of a schema rollout, and no
rollout is ever observed in it: starting a rollout writes `:in_progress` and a start
timestamp in the same operation, before any per-tenant row exists.

The state is not surplus. Beginning a rollout is two steps — create the rollout,
then enumerate the tenants it applies to — and `:pending` names the interval
between them. This change declares the state and does not build the producer.

#### Scenario: A rollout is never observed pending

- **WHEN** a rollout is started
- **THEN** it is `:in_progress`
- **AND** no sequence of actions produces a rollout in `:pending`

#### Scenario: The producerless state is declared, not removed

- **WHEN** the rollout's lifecycle is inspected
- **THEN** `:pending` is among its states
- **AND** no transition names it as a source or a target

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
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `name` | `String` | no | yes | -- |
| `plan` | `Atom` | no | yes | `:free` |
| `provision_claim_expires_at` | `UtcDatetimeUsec` | yes | no | -- |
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
  action.type in [:create, :update, :destroy]
Then:
  forbid_unless: actor.platform_admin? == true
  authorize_if: always true
  
When:
  action.type == :read
Then:
  authorize_if: id == {:_context, :tenant_id}
```

<!-- ash-derived:end -->
