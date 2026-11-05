## Context

`split-the-flow-runtime-from-agent-words` separates the flow runtime from
the agent DSL; `tell-a-caller-when-its-signal-missed-the-run` fixes what a
late signal answers; `state-the-public-surface` gives modules tiers and
`facade:`. With those landed, the remaining width is the layering itself:
facade over pass-through over implementation.

## Decisions

### D1. Two entries by caller, not by layer

Process authors use `Lagrange.Engine.Flow` (start, signal, status). Chat
products use `Port.AgentRuns`. Each entry calls the implementation
directly. Alternative: one `Lagrange.Engine.Runs` facade for both
(rejected: a chat run carries thread, transcript and tier options a
process never sees, and one facade would grow both option sets).

### D2. Split the domain by what a product reads

Threads (thread, message, transcript resources), runs (run, stage,
artifact, step register) and gates (gate, ask, check) follow the
references Axonn makes today; the split list is printed from
`Gatehouse.Graph.References` before the move and reviewed. A `define`
stays public only when a declared product names it; the rest take
`tier: :internal` and a `facade:`.

### D3. Reactor inside a step, not instead of the runner

`step :name, reactor: Mod` compiles to a `Flow.Step` whose `run/2` calls
`Reactor.run(Mod, state, context, async?: false)` inside the step's
transaction boundary. Reactor already runs compensate and undo for its
own steps, so the flow step needs none of its own for them. The
remaining `Flow.Step` callbacks (`estimate`, `status`, `cancel`) are
about durable jobs Reactor does not model and keep their names;
`compensate` keeps Reactor's signature. Task 3.1 is a spike that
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
