## Context

Three findings from `route-effects-by-commit-point` (2026-11-05) share
one root. A piece of work that outlives its request loses the tenant
it ran under: the durable listener's stored actor, the outbox check, and
a run whose actor left. Each is a tenant-isolation or money question,
so the change is `critical`.

## Decisions

### D1. The listener's job checks membership against its own tenant

`AshOban.ActorPersister.store/1` receives the actor only, so the stored
map cannot learn the tenant from its argument. The job, however, runs
under a tenant: AshOban keeps it in the job's arguments. The check
therefore moves to where both are known. The kernel's persister keeps
loading the user. The engine's listener entry point compares the
loaded user with the job's tenant through `Binding.member?/2`, the same
call the run path uses (`actor_persister.ex:32`). A stored map that
names a tenant keeps its own check, so a run is unchanged. A stored map
without a tenant is no longer trusted: `member?(_user, nil)` stops
answering `true` for a tenant job.

Alternatives: put the tenant into the actor's metadata before
`store/1` (rejected: every caller that builds an actor would have to
remember it, and a job stored before the change would still pass);
store the tenant in a second job argument the persister reads
(rejected: `lookup/1` gets the stored map only).

### D2. `recorded?/3` takes the tenant and refuses to guess

A tenant-scoped effect checked without a tenant raises
`ArgumentError` naming the effect. That is a bug in the caller, and an
answer drawn from every tenant is wrong. An effect the outbox stores
without a tenant (a platform effect) keeps `recorded?/2`.

### D3. A run its actor left records pending compensations

The run's failure detail gains `compensation_pending`: the finished
steps that declare a compensation, newest first. `compensate/2` takes
the run and an actor. It loads the actor through the same check as a
step (`RoleContext.step_scope/1`). It runs the pending compensations
through the runner's existing `compensate/2` in the order `failed/3`
uses, and records each result in the detail. A second call finds
nothing pending and does nothing. The actor must be a member of the
run's tenant and pass the run's policies. Otherwise the call is
refused and nothing runs.

Alternatives: compensate as the runner with a tenant-only scope
(rejected by D1 of `act-for-a-person-through-ash-actions`); retry the
run with a new actor (rejected: the steps were decided for the old
person).

### D4. The check sits in the kernel's listener wrapper (implementation, 2026-11-05)

The engine has no listener entry point of its own: every durable
listener runs through `Lagrange.Outbox.Listener.run/4`, the wrapper
`platform/FR-121` names. The check sits there, before the receipt is
read. It reads the context's actor and tenant, which the
`AshOban.Signals` worker filled from the job, and answers
`AshOban.Errors.CancelJob` with `:actor_unavailable`, which the worker
turns into `{:cancel, :actor_unavailable}`. The log line names the
listener, the job id and the tenant, never the user. The kernel's
persister is unchanged: a job without a tenant loads its actor as
before. The scenarios' test lives in the engine package, as the
contract places it, with a test-only emitter and listener.

### D5. An effect is tenant-scoped when the outbox holds it per tenant (implementation, 2026-11-05)

The resource DSL does not mark an effect as a tenant's or the
platform's, and `recorded?/3` sees only the effect's name. The outbox
therefore answers from its own rows: an effect is tenant-scoped when
any run of it carries a tenant. `recorded?(effect, key, nil)` raises
`ArgumentError` naming the effect for such an effect, and otherwise
answers for the rows without a tenant. `recorded?/2` is `recorded?/3`
with `nil`, so a platform effect keeps its call. A tenant effect the
outbox has never recorded answers `false` without raising: nothing of
another tenant's can be read yet. The upgrade step keyed to the
commit that made the change (`8292ced0`) prints one notice per product
call of `recorded?/2`, naming its file and line, and rewrites nothing:
only the caller knows the tenant.

### D6. The results are run events written after the end (implementation, 2026-11-05)

The failure detail lives on the terminal event, and run events are
append-only: nothing rewrites the terminal one. Each compensation's
result is the `:step_compensated` or `:compensation_failed` event the
runner already writes, and the detail the call answers is the terminal
detail with those results applied: `"compensated"` and
`"compensation_failed"` name the steps, and `"compensation_pending"`
keeps the rest. `RunEvent.Validations.RunIsLive` refuses any event after
the end; it now exempts these two kinds when the writer marks the
changeset `compensation_after_end: true`, as only
`Lagrange.Engine.Flow.LeftWork` does. A failed compensation is a result
too: it leaves the pending list, since the runner already spent the
step's attempts, and an operator takes it from there.

The call is the generic action `Run.compensate`, through
`Lagrange.Engine.compensate_run(run_id, scope: scope)`. The run is read
as the caller, so another tenant's run is not found. Its policy asks for
the `runs:write` grant, so an API token without it is refused while a
person passes, and the action then loads the caller through
`RoleContext.step_scope/1` with the caller's reference in the run's
snapshot, which refuses anyone who is not a member of the run's tenant.
Each step is undone in its own transaction holding the run's row lock,
and the step is checked as pending again under that lock: a second
caller waits, then finds the result. A crash after a compensation
answered and before its event was written runs it again on the next
call, so a compensation stays safe to run twice, as `failed/3` already
requires.

## Reuse record

- `AshOban.ActorPersister`, `AshOban.lookup_actor/3` and the kernel's
  `Lagrange.Accounts.ActorPersister`.
- `Lagrange.Accounts.Binding.member?/2`.
- `Lagrange.Engine.Run.Changes.RecordActor`, which already stores the
  tenant for runs.
- `Lagrange.Engine.RoleContext.step_scope/1` and the runner's
  `compensate/2` and `finished/1`.
- `Lagrange.Outbox` and the effects test kit
  (`Lagrange.Resource.Effects.Testing`).
- The upgrade steps of `lagrange_kernel.upgrade` for the `recorded?`
  call sites (`platform/FR-075`).

## Enforcement

- A property test over generated tenants, users and memberships proves
  that no listener job runs its action for a non-member
  (`engine/FR-570`).
- `recorded?/3` raises on a missing tenant for a tenant-scoped effect,
  so a caller that forgets the tenant fails its test at once
  (`platform/FR-140`).
- The compensation entry point goes through `step_scope/1`, the one
  place the actor is checked (`engine/FR-571`).

## Risks / Trade-offs

- **Jobs stored before the change.** A job for a user who is still a
  member keeps running. A job for a user who left is cancelled, which
  is the fix.
- **Compensation stays a person's act.** A tenant whose admins never
  look at failed runs keeps the half-done work. The run view shows the
  pending list, and that is the most the platform can do without acting
  for nobody.

## Open Questions

None.
