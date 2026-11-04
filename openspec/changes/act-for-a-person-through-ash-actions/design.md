## Context

See proposal.md, Why. Facts that shape the design, checked against the
code on 2026-11-05:

- `RoleContext.scope_for/1` is already the one place that rebuilds a run's
  scope from `scope_snapshot`, and its doc names it as the place that must
  start returning an actor (`roles/context.ex:107-119`). It answers
  `{:ok, scope} | {:error, term}`. Its callers are `flow/runner.ex:156`,
  `roles/context.ex:88` and `workers/stage_worker.ex:110` and `240`.
- `scope_snapshot` is a JSON map. An actor struct stored there comes back
  as a plain map, not a record a policy can check. `Flow.Runner.start/3`
  writes only `%{"tenant_id" => tenant_id}` (`flow/runner.ex:135`) and
  passes the caller's scope to `:admit_flow`; a child run copies its
  parent's snapshot (`flow/runner.ex:1123`).
- `lagrange_engine` is a framework package: it depends on
  `lagrange_kernel` only in test (ADR 0008), so its lib code cannot name
  `Lagrange.Accounts`. `Lagrange.Scope` (`lagrange_resource`) has a tenant
  source seam (`Lagrange.Scope.TenantSource`, bound by the kernel to
  `Lagrange.Tenancy`) and no actor source.
- The action executor calls `Ash.ActionInput.for_action(action, %{},
  scope: ctx.scope)` and `Ash.run_action/1` (`flow/runner.ex:688-692`): it
  runs a generic action only, with no input.
- MCP tools are `Lagrange.Engine.Tool` modules with optional
  `definition/1` and `call/3`. The `tool` entity of the `tools` section
  takes `name`, `implementation` (required) and `mcp`; exposure is per
  pipeline (`Tools.exposed/1`), not per step. The server lists tools per
  grant (`engine/mcp.ex:102-119`) and calls `tool.call(arguments, grant,
  opts)` with no person scope; `run_tool/3` passes `[]`. No mechanism
  turns an Ash action into a tool.
- A flow `ask:` opens its gate once the step finishes
  (`Gates.open(stage, step.ask, authorize?: false)`), and a gate carries
  an `awaited` map shown to the person. Asks already carry approve, skip,
  patch, replace and variant answers (`flow/asks.ex`), and
  `Asks.attributed/2` adds the deciding actor's id to a decision.

## Goals / Non-Goals

Goals: inside a flow, the product's policies decide exactly as they do on
a screen; no model writes without a person. Non-goals beyond the proposal:
no new identity model, no change to how asks are drawn.

## Decisions

### D1. Store a reference through AshOban's actor persister, reload per step

A change on `Run`'s `:admit_flow` and `:admit` writes
`scope_snapshot["actor"]` from the action's actor through
`AshOban.store_actor/3`, with the snapshot's tenant added to a map it
stores, or `"platform"` when the caller passes `actor: :platform`.
`scope_for/1` reloads it through `AshOban.lookup_actor/3`. The persister is
`AshOban.ActorPersister`, the behaviour ash_oban already has, named by
`config :ash_oban, :actor_persister`; there is no seam of our own. The
kernel's `Lagrange.Accounts.ActorPersister` stores a user as
`%{"resource" => ..., "id" => ..., "tenant_id" => ...}` and its `lookup/1`
answers an error when the user holds no membership in that tenant; a
product with its own access model configures its own. The engine never
names an accounts resource, and `route-effects-by-commit-point` uses the
same persister for a durable listener's actor. A reference that no longer
loads answers `{:error, :actor_unavailable}`, and the runner fails the run
before the step's executor runs rather than falling back to a tenant-only
scope. `"platform"`, a missing reference and an unconfigured persister
give a `nil` actor, as today, so runs admitted before this change finish
as they started.

The reference comes from the action's actor, never from the caller's
`scope_snapshot`: `:admit` and `:admit_flow` accept the snapshot, so a
reference a caller wrote itself is dropped, and only the engine's own
admission with `authorize?: false` (a child run copying its parent's)
keeps the one it is handed. `actor: :platform` writes `"platform"`,
which is kept. An actor the persister does not store, such as an
operator, leaves no reference and keeps today's `nil` actor.

`RoleContext.step_scope/1` is the step's entry: on
`{:error, :actor_unavailable}` it fails the run with `:execution_failed`
and the detail reason `"actor_unavailable"` under a tenant-only scope, and
cancels the job, so no executor runs. It does not run the flow's
compensations: undoing a step is a write too, and the person it would act
for is gone. The flow runner and the stage worker both enter through it,
so a conversation run stops the same way.

`AshOban.ActorPersister.store/1` gets the actor only, so the engine adds
the tenant to the stored map. A durable listener's job keeps its tenant
apart, so its stored actor carries no tenant and its lookup loads the user
without the membership check.

Alternatives: a `Lagrange.Scope.ActorSource` seam beside the tenant source
(the first draft; cut by the owner's simplification review because
`AshOban.ActorPersister` is the same contract and route-effects needs it
anyway); store the whole actor map (rejected: stale roles and a map
policies cannot match); keep the actor in the Oban job args (rejected: the
run, not the job, outlives the request, and a retry would lose it); name
`Lagrange.Accounts` from the engine (rejected: ADR 0008 layering).

### D2. One scope for actions and tools

Both call sites take the scope from `scope_for/1`. There is no separate
tool identity: a tool call is the run's actor calling an Ash action. The
grant still limits which tools a run may list; the policy decides what a
call may do. The action executor also passes, from the step's state, the
arguments the action declares, so an `:approve` action can name the
payment it approves; today it passes `%{}`. The executor still runs
generic actions only. The stage records `actor_ref` and `action_ref`
(resource and action), and `Flow.status/2` returns them per step.

## Reuse record

- `RoleContext.scope_for/1`: reused as the single reload point.
- `Lagrange.Scope`: reused; it already carries an actor.
- `AshOban.ActorPersister`, `AshOban.store_actor/3` and `lookup_actor/3`:
  reused as the actor reference, with no seam of our own.
- Ash policies: reused unchanged; the product's checks decide.
- `ash_ai`: candidate for action tools, deferred with `engine/FR-556`.

Enforcement: `scope_for/1` answers `{:error, :actor_unavailable}` and the
runner fails the run; scenario tests pin it.

## Risks / Trade-offs

- Reloading the actor per step costs one read per step. Steps are already
  several writes each.
- A long approval run fails if its author leaves the company. That is the
  safe outcome; reassigning a run's actor is a later change.
- Runs admitted before the change keep a `nil` actor and today's
  behaviour until they finish.
- The action executor runs generic actions only and takes arguments by
  name from the state. A flow that needs an update action wraps it in a
  generic action; widening the executor is a later change.
- A tool call on a run's grant whose person no longer loads answers the
  model a tool failure and does not run the tool, the same rule a step
  follows (`engine/FR-554`). A stage body's `run_tool/3` uses the step's
  own scope when its context carries one.
- An action's arguments are the ones it declares, taken by name from the
  run's input and then from the outputs of the steps it reads (`inputs:`),
  in order, a later read winning. Keys the action does not declare are
  left out, so a step's other outputs never reach the action as unknown
  inputs.

## Deferred

- `engine/FR-556` (a model's write waits for a person) and its tasks: an
  action tool, a proposed write recorded on the stage, the approved write
  run in the decide's transaction, and a verifier for a write tool without
  an ask. Deferred by the owner's simplification review: no product
  exposes an Ash write action to a model yet, and a `:model` step with an
  `ask` followed by an `{:action, resource, action}` step already gives
  propose-then-commit under the approver's policies. `ash_ai` is evaluated
  when it returns.

## Open Questions

Settled here:

- No `require_actor?` switch: cut by the owner's simplification review.
  A run admitted without an actor keeps today's tenant-only scope.
- Reassigning a run's actor is out of this change. When it comes, it is a
  recorded `Run` action under the product's policy, not an ask.
