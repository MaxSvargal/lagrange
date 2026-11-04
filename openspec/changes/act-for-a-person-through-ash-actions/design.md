## Context

See proposal.md, Why. Facts that shape the design:

- `RoleContext.scope_for/1` is already the one place that rebuilds a run's
  scope from `scope_snapshot`, and its doc names it as the place that must
  start returning an actor (`roles/context.ex:107-119`).
- `scope_snapshot` is a JSON map. An actor struct stored there comes back
  as a plain map, not a record a policy can check.
- The action executor calls `Ash.ActionInput.for_action/4` with the
  context's scope (`flow/runner.ex:688-692`); MCP tools are listed and
  called per grant (`engine/mcp.ex`).
- Asks already carry approve, skip, patch, replace and variant answers
  (`flow/asks.ex`).

## Goals / Non-Goals

Goals: inside a flow, the product's policies decide exactly as they do on
a screen; no model writes without a person. Non-goals beyond the proposal:
no new identity model, no change to how asks are drawn.

## Decisions

### D1. Store a reference, reload per step

Admission stores `%{"actor" => %{"resource" => ..., "id" => ...}}`.
`scope_for/1` loads it with the platform actor and `authorize?: false`
for the load only, then builds the scope with the loaded record. A person
whose record no longer loads, or who left the tenant, fails the step
rather than letting it fall back to a tenant-only scope.

Alternatives: store the whole actor map (rejected: stale roles and a map
policies cannot match); keep the actor in the Oban job args (rejected: the
run, not the job, outlives the request, and a retry would lose it).

### D2. One scope for actions and tools

Both call sites take the scope from `scope_for/1`. There is no separate
tool identity: a tool call is the run's actor calling an Ash action. The
grant still limits which tools a run may list; the policy decides what a
call may do.

### D3. Writes from a model become asks

A transformer finds tools that expose create, update or destroy actions
and requires an `ask` on the step. The model's arguments become the ask's
proposed input; the person may approve, patch or reject it. The action
runs at approval with the approver's actor. This keeps "orchestration by
code, models for language" (ADR 0007, decision 2) at the point where money
or stock would move.

Alternatives: trust a per-action `model_safe?` flag (rejected: one wrong
flag books a wrong amount); forbid write tools outright (rejected: an
assistant that drafts a document is useful when a person posts it).

### D4. `ash_ai` evaluated, not adopted here

`ash_ai` derives model tools from Ash actions, passes the actor into the
action, and ships an MCP server. The engine already has its own grant-
scoped MCP server, ceilings per tool and metering. The evaluation compares
the two on: actor passing, per-run grants, ceilings, metering hooks, and
the ask on write tools. The likely outcome is to take its action-to-tool
derivation and keep the engine's server. That is a separate change once
measured.

## Reuse record

- `RoleContext.scope_for/1`: reused as the single reload point.
- `Lagrange.Scope`: reused; it already carries an actor.
- `Lagrange.Engine.Flow.Asks`: reused for the write proposal.
- Ash policies: reused unchanged; the product's checks decide.
- `ash_ai`: candidate, evaluated in D4, not added to `mix.lock` here.

Enforcement: the transformer fails compilation for a write tool without an
ask; `scope_for/1` returns `{:error, :actor_unavailable}` and the runner
fails the step; scenario tests pin both.

## Risks / Trade-offs

- Reloading the actor per step costs one read per step. Steps are already
  several writes each.
- A long approval run fails if its author leaves the company. That is the
  safe outcome; a product may reassign the run's actor through an explicit
  action recorded on the run.
- Runs admitted before the change keep a `nil` actor and today's
  behaviour until they finish.

## Open Questions

- Should a product be able to require an actor on every admission
  (refuse `nil`) from day one, or only after its old runs finish?
- Who may reassign a run's actor, and is that an ask of its own?
