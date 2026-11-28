## Why

`close-the-tenant-gaps-of-durable-listeners` closed the membership gap for one entry point and left two risks of the same kind:

- **A durable job outside `Lagrange.Outbox.Listener` still acts for a non-member.** The membership check sits in the listener wrapper (`packages/lagrange_kernel/lib/lagrange/outbox/listener.ex:73-84`, that change's D4). The kernel's persister still answers `member?(_user, nil) -> true` (`packages/lagrange_kernel/lib/lagrange/accounts/actor_persister.ex:35`), and `AshOban.lookup_actor/3` hands it no tenant. So a product's `signals_in` listener delivered by `AshOban.Signals` that is a plain generic action, or an AshOban trigger on a tenant resource that persists a user, loads a user who left the tenant and acts as them. That is the tenant-isolation harm `engine/FR-570` exists to prevent, on every path but one.
- **A compensation can run twice.** That change's D6: "A crash after a compensation answered and before its event was written runs it again on the next call, so a compensation stays safe to run twice." The platform asks every product compensation to be idempotent and gives it nothing to be idempotent with. A refund or a stock release done twice is a wrong amount in someone's books.

## What Changes

- **Every durable job that loads a person checks membership.** A job of a tenant (a signal delivery or a trigger) that runs with a stored user runs only while the user is a member of the job's tenant, whatever module the listener or trigger is. The signal listing reports a durable listener on a tenant signal that does not go through the checked entry, and the platform's own triggers are listed with the actor they run as.
- **A compensation gets a stable key.** Each compensation receives an idempotency key derived from the run, the step and the step's recorded result, identical on every re-run of the same compensation, so a product's external call can deduplicate. The key is in the `:step_compensated` and `:compensation_failed` events.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: `engine/FR-591` (every durable job checks membership), `engine/FR-592` (a compensation's key).

## Impact

- `lagrange_kernel`: `Lagrange.Outbox.SignalListing` (a finding), `Lagrange.Accounts.ActorPersister` (the nil-tenant clause, D1).
- `lagrange_engine`: the AshOban triggers of `Run.Lifecycle`, `Gate` and `ClientError` (listed, D2); `Lagrange.Engine.Flow.Context` and the runner's `compensate/2` (the key).
- Products: a product listener on a tenant signal not built on `Lagrange.Outbox.Listener` is reported by `mix lagrange.signals` (or its successor) until it is; a compensation may read `context.idempotency_key`.

## Non-Goals

- Changing `engine/FR-570`'s cancellation, its log line or its reason.
- Exactly-once compensation across a crash. The platform cannot know whether an external call took effect; it gives the call a key that makes a second one harmless where the provider honours keys.
- Retrofitting product compensations. Products adopt the key on their own schedule; the upgrade notice names each `compensate/2`.

## Assumptions

- `AshOban.lookup_actor/3` keeps its signature; the check cannot live in the persister alone (D1).
- The platform's own triggers run as the platform, not as a stored person; task 1.2 confirms each.

## Consumers

- Axonn and Reelsberry: listeners on tenant signals and any `compensate/2`; RESHER: its change 151 flows.

Cost: one listing finding, one entry check reused, one key in the step context and two events.
Escape hatch: a listener that must act without a person runs as the platform actor and stores no user.
