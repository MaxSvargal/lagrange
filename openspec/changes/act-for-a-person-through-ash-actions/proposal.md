## Why

A run does not know whom it acts for. The run's comment says
`scope_snapshot` holds "Tenant and actor as of run start"
(`packages/lagrange_engine/lib/lagrange/engine/run.ex:306`), but admission
writes only the tenant (`flow/runner.ex:135`). `RoleContext.scope_for/1`
says the actor "is `nil` today for every run", and that a `nil` actor is
why every engine policy scopes on the tenant alone
(`roles/context.ex:107-119`). So:

- An `{:action, resource, action}` step runs the product's Ash action with
  a tenant-only scope (`flow/runner.ex:688-692`). A product policy that
  says "a cashier may post a receipt, a manager may approve it" cannot hold
  inside a flow; either the action allows any tenant scope, or the step
  fails.
- The admin kit runs the same kind of action with the person's actor
  (`packages/lagrange_admin_kit/lib/lagrange_admin_web/item_action.ex:165`).
  The same action behaves differently by caller.
- A model reaches tools through the engine's MCP server, scoped by a grant
  (`engine/mcp.ex:102-119`), not by a person. Nothing stops a model's tool
  call from writing an amount or a quantity that no person approved.

For an accounting product (RESHER) both are refusal-grade harms under the
user rule: a wrong amount in the books, or a person doing through a flow
what policy forbids them to do directly.

## What Changes

- **A run records the person it acts for.** Admission stores an actor
  reference (resource and primary key) taken from the caller's scope, or
  `:platform` for a run the platform starts. Each step reloads that actor
  and builds its scope from it. An actor that no longer loads fails the
  step with a named reason.
- **Actions and tools run as that person.** The `{:action, ...}` executor
  and the MCP tools a run's model calls pass the reloaded actor, so the
  product's Ash policies decide. A forbidden action fails the step with the
  policy error, recorded on the step.
- **A model proposes; a person commits.** An Ash action exposed to a model
  as a tool that creates, updates or destroys runs only after an `ask` on
  that step is approved by a person whom policy allows to run it. The
  model's call becomes the ask's proposed input. Read actions run directly.
- **Every step names its actor.** The step record carries the actor
  reference and the action it ran, readable in `Flow.status/2` and the
  run's events.
- **`ash_ai` is evaluated** against the engine's MCP server as the source
  of action tools (design D4), not adopted in this change.

## Non-Goals

- End-user identity itself. Accounts own who a person is; this change only
  carries the reference through a run.
- Changing operator or platform-admin bypasses.
- Letting a model approve its own proposal, or a person approve a proposal
  policy would not let them run.
- Moving engine policies off the tenant check. They gain an actor; whether
  to tighten them is a later change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: adds `engine/FR-554` (a run records and reloads its actor),
  `engine/FR-555` (actions and tools run under that actor) and
  `engine/FR-556` (a model's write waits for a person).

## Impact

`lagrange_engine`: admission writes the actor reference; `scope_for/1`
reloads it through a configured actor source; the action executor and MCP
tool calls pass it; a verifier requires an ask on a flow with model-callable
write tools; two fields on the step, `actor_ref` and `action_ref`. Runs
admitted before the change keep a `nil` actor and behave as today. No
product change is required; a product that wants person policies inside
flows starts admitting runs with an actor.

## Consumers

- Axonn: `apps/axonn/lib/axonn/studio/parked_run.ex` has the person's scope at admission and keeps only the tenant and the locale, so a design run cannot act as its owner.
- RESHER: approval routes and document chains run posting and approval actions whose policies depend on the person; an assistant may draft a document but never post it.

Cost: one actor reference on the run, one reload, two call sites passing the actor, one verifier for write tools, two step fields.
Escape hatch: a product admits a run with `actor: :platform` and keeps today's tenant-only behaviour for that flow.
