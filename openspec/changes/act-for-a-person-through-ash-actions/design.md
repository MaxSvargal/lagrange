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

### D1. Store a reference, reload per step, through a seam

A change on `Run`'s `:admit_flow` and `:admit` writes
`scope_snapshot["actor"]` from the action's actor: `%{"resource" => ...,
"id" => ...}`, or `"platform"` when the caller passes `actor: :platform`.
`scope_for/1` reloads it through an actor source, a new seam beside the
tenant source: `Lagrange.Scope.ActorSource` in `lagrange_resource`, named
by `config :lagrange_resource, :actor_source`, with `reference(actor)` and
`load(reference, tenant_id)`. The kernel binds it, as it binds
`:tenant_source` (`packages/lagrange_kernel/mix.exs`), to a source that
loads the user and answers `:error` when the user holds no membership in
the tenant; a product with its own access model binds its own. The engine
never names an accounts resource, and `route-effects-by-commit-point`
reuses the same seam to store and reload a durable listener's actor. A
reference that no longer loads answers `{:error, :actor_unavailable}`,
and the runner fails the step before its executor runs rather than
falling back to a tenant-only scope.
`"platform"` and a missing reference give a `nil` actor, as today.

`config :lagrange_engine, require_actor?: true` makes admission refuse a
run with neither, naming the flow; the default is `false` so runs
admitted before this change finish as they started.

Alternatives: store the whole actor map (rejected: stale roles and a map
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

### D3. Writes from a model become asks

The `tool` entity gains `action: {resource, action}`, exclusive with
`implementation`. One engine module, `Lagrange.Engine.Tools.ActionTool`,
serves every action tool: `definition/1` derives the tool's input from
the action's arguments, and `call/3` runs a read action at once under the
run's scope. For a create, update or destroy action, `call/3` records the
call on the stage's `action_ref` with its input, marked proposed, runs
nothing and answers the model that the call awaits a person. A verifier
fails compilation when a flow exposes a write action tool over MCP and a
`:model` step of that flow declares no `ask`, naming the flow, the step
and the action. When the step finishes, its ask opens with the proposal
in `awaited`. Approving it runs the action in the decide's transaction
with the approver's scope; a policy error fails the decide, which rolls
back and leaves the gate open. This keeps "orchestration by code, models
for language" (ADR 0007, decision 2) at the point where money or stock
would move.

Alternatives: trust a per-action `model_safe?` flag (rejected: one wrong
flag books a wrong amount); forbid write tools outright (rejected: an
assistant that drafts a document is useful when a person posts it).

### D4. `ash_ai` evaluated, not adopted here

`ash_ai` derives model tools from Ash actions, passes the actor into the
action, and ships an MCP server. It is not in `mix.lock`. The engine
already has its own grant-scoped MCP server, ceilings per tool and
metering. The evaluation compares the two on: actor passing, per-run
grants, ceilings, metering hooks, and the ask on write tools. The likely
outcome is to take its action-to-tool derivation and keep the engine's
server. That is a separate change once measured; `ActionTool` (D3) is
small enough to replace.

## Reuse record

- `RoleContext.scope_for/1`: reused as the single reload point.
- `Lagrange.Scope`: reused; it already carries an actor.
- `Lagrange.Config.seam!/2` and the `TenantSource` shape: reused for the
  actor source seam.
- `Lagrange.Engine.Flow.Asks` and the gate's `awaited`: reused for the
  write proposal.
- Ash policies: reused unchanged; the product's checks decide.
- `ash_ai`: candidate, evaluated in D4, not added to `mix.lock` here.

Enforcement: the verifier fails compilation for a write tool without an
ask; `scope_for/1` answers `{:error, :actor_unavailable}` and the runner
fails the step; scenario tests pin both.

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
- Exposure is per pipeline, so every `:model` step of a flow with a write
  tool must declare an ask, even one that never calls it. The verifier
  says so by step.

## Open Questions

Settled here:

- A product requires an actor through `require_actor?`, off by default,
  so it can turn it on once its old runs finish.
- Reassigning a run's actor is out of this change. When it comes, it is a
  recorded `Run` action under the product's policy, not an ask.
