## Context

Read on `main` (ebcf892d): the kernel persister stores a user as resource and id and loads it with `member?(user, stored["tenant_id"])`; nothing stores `"tenant_id"`, so the clause `member?(_user, nil) -> true` answers every lookup. `Lagrange.Outbox.Listener.run/4` checks `Binding.member?(user, tenant)` from the action context before running. `AshOban.lookup_actor(actor_json, actor_persister, default_actor)` passes no tenant. `Lagrange.Outbox.SignalListing` already lists each listener with its delivery and commit point. Engine resources with AshOban triggers: `Run.Lifecycle`, `Gate`, `ClientError`. `Lagrange.Engine.Flow.Step.compensate(result, context)` is the product callback.

## Goals / Non-Goals

Goal: no durable path acts for a non-member; a twice-run compensation is harmless where the product uses the key.

## Decisions

### D1. One checked entry, and a listing that names the rest

The persister cannot check membership: it is not told the tenant. The check stays in one entry, `Lagrange.Outbox.Listener.run/4`, and every durable listener on a tenant signal must go through it. `SignalListing` reports a listener whose delivery is `AshOban.Signals` on a signal with a `tenant_id` argument and whose action is not implemented by `Lagrange.Outbox.Listener`. The persister's nil-tenant clause stays for jobs with no tenant (`engine/FR-570/S3`'s "as before" for tenantless jobs). Alternative: store the tenant in the persisted actor map at `store/1`. Rejected: `store/1` receives only the actor, and a user's current binding is not the job's tenant. Alternative: patch AshOban to pass the tenant. Rejected for now; recorded as an upstream proposal (task 3.1).

### D2. The platform's triggers run as the platform

Each AshOban trigger on an engine resource is read once: it runs with no stored user, or with the platform actor. A trigger that persists a user is moved to the platform actor or through the checked entry. The listing gains the triggers, so a new one is seen.

### D3. The key is derived, not stored

`idempotency_key = sha256(run_id <> step <> attempt digest of the recorded result)` in hex, put on the context as `idempotency_key` before `compensate/2` and written on the result event. Derived from recorded facts, the key is the same on every re-run without a write before the call, which is the write a crash would lose. Alternative: write an intent event first. Rejected: it adds a write per compensation and still cannot tell whether the external call landed.

## Enforcement

- `engine/FR-591`: the listing's finding in `precommit` through the existing signals step, and a property test over generated listeners, tenants and memberships.
- `engine/FR-592`: a test that crashes the runner between the answer and the event and compares the keys of the two calls.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Lagrange.Outbox.Listener.run/4` and `acting_for_member?/1` | Reused as the only check. |
| `Lagrange.Outbox.SignalListing` | Extended with one finding and the trigger rows. |
| `Lagrange.Accounts.ActorPersister` | Unchanged except its doc; D1 says why. |
| `Lagrange.Accounts.Binding.member?/2` | Reused. |
| `Lagrange.Engine.Flow.LeftWork` and the runner's `compensate/2` | Reused; the key is added to the context they build. |
| `:step_compensated` / `:compensation_failed` events | Reused; one field more. |
| `Lagrange.Product.Upgrade.notice_calls/3` | Reused to name product `compensate/2`. |

## Risks / Trade-offs

- [A product listener built some other way is reported and keeps running] → The finding names it and the upgrade notice says how to wrap it; reporting first matches `testing/FR-059`'s rule that a new finding reports before it fails.
- [A provider ignores idempotency keys] → The key does not help there; the product's compensation still has to check state. The doc says so.

## Migration Plan

Lagrange first; products see the finding and the notice at `mix lagrange.upgrade`. No data migration. Rollback is a revert.

## Open Questions

- Should the finding fail instead of report once products have wrapped their listeners? Deferred to a person after one release.
