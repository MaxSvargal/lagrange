## Context

`split-the-flow-runtime-from-agent-words` separates the flow runtime from
the agent DSL and adds `Flow.runs_for/2` and `opts[:subject]` on
`Flow.Runner.start/3`; `park-a-flow-on-a-spent-bound` and
`configure-flows-as-rows-over-coded-steps` change `Flow.Runner` and the
step contract; `close-the-tenant-gaps-of-durable-listeners` adds
compensation through the runner's `compensate/2`. This change lands
after all four, so `Flow.start/3` wraps the runner they leave; `tell-a-caller-when-its-signal-missed-the-run` fixes what a
late signal answers; `state-the-public-surface` gives modules tiers and
`facade:`. With those landed, the remaining width is the layering itself:
facade over pass-through over implementation.

## Decisions

### D1. Two entries by caller, not by layer

Process authors use `Lagrange.Engine.Flow`: `start/3`, a thin entry
over `Flow.Runner.start/3` (`flow/runner.ex:131`, which admits the run
and enqueues its first step) passing `scope`, `actor` and `subject`
through, not over `enqueue/3`, which only queues a step of a run that
already exists; `signal/4`; `status/2`; and `runs_for/2`. Chat
products use `Port.AgentRuns`. Each entry calls the implementation
directly. Alternative: one `Lagrange.Engine.Runs` facade for both
(rejected: a chat run carries thread, transcript and tier options a
process never sees, and one facade would grow both option sets).

### D2. Split the domain by what a product reads

Four domains. `Lagrange.Engine.Gates` (gate orchestration) and
`Lagrange.Engine.Checks` (declared checks) are existing modules, so the
gate domain is named `Decisions`.

| Domain | Resources |
|---|---|
| `Lagrange.Engine.Threads` | Thread, Message, ReplySuggestion |
| `Lagrange.Engine.Runs` | Run, Stage, StageToolCount, Invocation, RunEvent, RunDirective, RunCursor, RunWall, Artifact, TenantAdmission |
| `Lagrange.Engine.Decisions` | Gate |
| `Lagrange.Engine.Tuning` | Profiles.Layer, Evals.Experiment, Evals.ExperimentArm, Evals.ExperimentAssignment, Evals.GoldenSet, Evals.Replay, Evals.ReplayPair, Prompt.Version, ClientError |

`TenantAdmission` counts a tenant's running runs and is written only at
run admission, so it is a runs resource. `Tuning` holds what an operator
tunes agents with and reads across tenants: profile layers, evals,
prompt versions, and `ClientError`, the browser errors seen in studio
previews, which operators read beside replays. No product names a
`Tuning` interface today; the agent pages that do move into the
optional package `lagrange_engine_admin`
(`split-the-core-from-the-agent-studio`), and the resources stay in the
engine package with their migrations.

The split list is printed from `Gatehouse.Graph.References` before the
move and reviewed. A `define` stays public only when a declared product
names it; the rest take `tier: :internal` and a `facade:`.

### D3. Reactor inside a step, not instead of the runner

`step :name, reactor: Mod` compiles to a `Flow.Step` whose `run/2` calls
`Reactor.run(Mod, state, context, async?: false)` inside the step's
transaction boundary. Reactor already runs compensate and undo for its
own steps, so the flow step needs none of its own for them. Every
`Flow.Step` callback keeps its name and signature: `estimate`, `status`
and `cancel` are about durable jobs Reactor does not model, and
`compensate/2` (`compensate(result, context)`) stays as it is because
`close-the-tenant-gaps-of-durable-listeners` task 3.1 calls the
runner's `compensate/2`. Renaming it to Reactor's arity would break
that caller for no product gain; a step that wants Reactor's
compensation names a reactor. Task 3.1 is a spike that
measures whether `Flow.Runner` shrinks; if it does not reach 900 lines
the target moves by SCR, not silently.

## Reuse record

- Reactor 1.0.7 (locked): step run, compensate and undo for D3.
- `Gatehouse.Graph.References` and the `facade:` tag from
  `state-the-public-surface` for D2 and `engine/FR-575`.
- `Lagrange.Product.Upgrade.rename_call/3` (kept until Igniter's
  `rename_function` works, debt 20) for `engine/FR-574/S3`.
- Rejected: Reactor as the durable runner (no park and resume);
  `Oban.Pro.Workflow` (paid, and a second job model).

## Enforcement

- `engine/FR-574/S2` is a snapshot test over `api.snapshot`.
- `engine/FR-575` is the product surface check with facades; the
  framework's own Boundary check (once `declare-the-public-surface-in-one-place`
  lands) refuses the internal names inside Lagrange.
- `engine/FR-576` is a flow test with a real reactor and the test repo.

## Risks / Trade-offs

- [Axonn churn] the `define` list is long; D2 publishes every read
  Axonn names today, so only writes move behind facades.
- [Reactor in a transaction] a reactor step that calls out to the world
  inside the step's transaction would hold it; the step DSL refuses
  `reactor:` together with `transaction: true`, and the default is off.

## Migration Plan

Add `Flow.start/3` and `Flow.signal/4`, move callers, then remove the
pass-throughs; split the domain; land the reactor step last. Rollback
per commit.

## Open Questions

None.
