## Why

`route-effects-by-commit-point` reported three gaps on 2026-11-05, and
each one still holds on `main`:

- **A durable listener can act for a person who left the tenant.**
  `Lagrange.Accounts.ActorPersister.store/1` writes only the user's
  resource and id
  (`packages/lagrange_kernel/lib/lagrange/accounts/actor_persister.ex:16`).
  The engine adds `tenant_id` for runs only
  (`packages/lagrange_engine/lib/lagrange/engine/run/changes/record_actor.ex:50`).
  A durable listener's job (AshOban signals) stores no tenant, so
  `lookup/1` reaches `member?(_user, nil)`, which answers `true`
  (`actor_persister.ex:31`). The listener's action then runs as a user
  whose membership was withdrawn after the signal.
- **`Lagrange.Outbox.recorded?/2` answers across tenants.** It filters
  by effect and key with no tenant
  (`packages/lagrange_kernel/lib/lagrange/outbox.ex:64-70`). Keys are
  unique per tenant (`route-effects-by-commit-point`), so a key recorded
  in tenant A makes the check say "recorded" for tenant B. The check is
  used by the effects test kit
  (`packages/lagrange_resource/lib/lagrange/resource/effects/testing.ex:21`,
  `:30`) and is a public callback
  (`packages/lagrange_resource/lib/lagrange/resource/effects/outbox.ex:22`).
- **A run whose actor is gone leaves finished steps undone and unseen.**
  When `RoleContext.step_scope/1` answers `:actor_unavailable`
  (`packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex:167`,
  `roles/context.ex:138-154`), the run fails and cancels. Compensation
  runs only from `failed/3` (`runner.ex:753-760`). The skip is
  deliberate: `act-for-a-person-through-ash-actions` design D1 says
  that undoing a step is a write too, and the person it would act for
  is gone. But nothing records which finished steps stay done. A tenant
  admin sees a failed run and cannot tell that money or stock moved
  half way.

This change comes after `act-for-a-person-through-ash-actions`, which
introduced the stored actor and `:actor_unavailable`. It also comes
after `route-effects-by-commit-point`, which made outbox keys unique
per tenant.

## What Changes

- **A durable listener's job acts only for a member of its tenant.** The
  stored actor carries the tenant the emitting action ran under. A job
  whose actor is not a member of the job's tenant is cancelled with
  `:actor_unavailable` and its action does not run.
- **`Lagrange.Outbox.recorded?` takes the tenant.** It answers only for
  that tenant's rows. A tenant-scoped effect checked without a tenant
  raises.
- **A run its actor left lists the work it left done.** The failure
  detail names each finished step that declares a compensation. A
  member of the run's tenant whom the policies permit can run those
  compensations as themself, once.

## Non-Goals

- Running compensations without a person. Design D1 of
  `act-for-a-person-through-ash-actions` stands.
- Changing which actors a durable listener stores. Operators and API
  keys still store `nil`.
- A migration of stored jobs. A job stored before this change carries no
  tenant and is judged by the job's own tenant.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: adds `engine/FR-570` and `engine/FR-571`.
- `platform`: adds `platform/FR-140`.

## Impact

- `packages/lagrange_kernel`: `Lagrange.Accounts.ActorPersister` and
  `Lagrange.Outbox.recorded?`.
- `packages/lagrange_resource`: the outbox callback and the effects
  test kit pass the tenant.
- `packages/lagrange_engine`: the listener job's actor check, the failure
  detail of a run its actor left, and the compensation entry point.

## Consumers

- axonn, Reelsberry, RESHER: no code change unless a product calls
  `recorded?/2` directly. That call becomes `recorded?/3`, and an upgrade
  step names each call site. Cost: one argument per call. Escape hatch:
  none. A cross-tenant answer is the defect being closed.
