## Why

A product that signals a run goes through three public layers that add
nothing to each other. `Lagrange.Engine.Port.AgentRuns.signal/4`
(`packages/lagrange_engine/lib/lagrange/engine/port/agent_runs.ex:237`)
checks state and maps errors, `Lagrange.Engine.signal/4`
(`lib/lagrange/engine/engine.ex:363`) is a one-line pass-through, and
`Flow.Signals.send/4` (`flow/signals.ex`) finally calls `deliver/3`.
8 of the port's 12 functions are `impl().x(...)` one-liners
(`port/agent_runs.ex:218-315`); the port exists so its fake
(`port/fake.ex`, 477 lines) can exist.

The engine's domain module is a phone book, not an interface: 23
resources, 177 `define` code interfaces and 12 more public functions and
`defdelegate`s (`engine.ex:426-444`) in one 462-line module (MEASURED
2026-11-05). `Lagrange.Engine.Flow` itself has one public function on
`main`, `status/2` (`flow.ex:32`); `split-the-flow-runtime-from-agent-words`
adds `runs_for/2` (its task 3.3) and the `opts[:subject]` of
`Flow.Runner.start/3` (its task 3.1). A process author still starts a run
through `Flow.Runner.start/3` (`flow/runner.ex:128`), an internal
module. Axonn names 13 internal-tier engine modules from `lib`, among
them `Flow.Runner` and `Workers.StageWorker`
(`state-the-public-surface/design.md:10`).

A product also learns two step models. `Flow.Step` declares `run`,
`compensate`, `estimate`, `status`, `cancel` and `version`
(`flow/step.ex:59-67`), while Reactor 1.0.7, already locked, has `run`,
`compensate` and `undo`, and products are told to use Reactor for
multi-domain work. Reactor appears in two framework `lib` files
(`hosting/provision.ex`, `kernel outbox/signal_listing.ex`).
`Flow.Runner` is 1,310 lines.

## What Changes

- **`Lagrange.Engine.Flow` is the one entry for a process run:**
  `start/3` (over `Flow.Runner.start/3`, carrying `opts[:subject]`),
  `signal/4`, `status/2` and `runs_for/2`. **BREAKING:**
  `Lagrange.Engine.signal/4` and the five `defdelegate`s go, with an
  upgrader step per call site.
- **`Port.AgentRuns` stays the one entry for a chat run** and loses its
  one-line pass-throughs: it calls the engine's internals directly, and
  its fake leaves `lib` with `take-test-code-out-of-lib`.
- **The engine domain splits** into `Lagrange.Engine.Threads`,
  `Lagrange.Engine.Runs`, `Lagrange.Engine.Decisions` and
  `Lagrange.Engine.Tuning`. (`Lagrange.Engine.Gates` and
  `Lagrange.Engine.Checks` are existing modules, so neither name is
  taken for a domain.) Their `define`s
  are internal except the reads products name; each internal one names
  its facade.
- **A flow step can run a Reactor.** `step :name, reactor: MyReactor`
  runs the reactor inside the step, compensation included, and keeps
  the flow's park, signal and wait around it. `Flow.Step` keeps its
  callbacks, `compensate/2` included, since
  `close-the-tenant-gaps-of-durable-listeners` calls the runner's
  `compensate/2`.

- **The run internals products still name** (added 2026-11-08): `Flow.Runner`, `Workers.StageWorker`, `Admission` and `Run.Request.Refused` get public replacements or move behind `Flow` and `Port.AgentRuns`. The other four internals products need are in `name-public-replacements-for-the-internals-products-use`.

## Non-Goals

- Replacing `Flow.Runner` with Reactor. Reactor has no durable park and
  resume, which is the runner's reason to exist.
- Wrapping Reactor in a Lagrange DSL. The step names a reactor module;
  the product writes plain Reactor.
- Changing signal semantics. `tell-a-caller-when-its-signal-missed-the-run`
  owns the answer a late signal gets.

## Metric

- Public hops from a product call to `Flow.Signals.deliver/3`: 3 today;
  target 1.
- Public functions on the engine's domain modules: about 189 today;
  target 40 or fewer, counted from `api.snapshot`.
- Internal-tier engine modules Axonn names from `lib`: 13 today; target 0.
- Step contracts a product developer learns: 2 today; target 1.
- `flow/runner.ex` lines: 1,310 today; target 900 or fewer.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: adds `engine/FR-574`, `engine/FR-575` and `engine/FR-576`.

## Impact

- `packages/lagrange_engine/lib/lagrange/engine/engine.ex` (split),
  `flow.ex`, `flow/runner.ex`, `flow/step.ex`, `port/agent_runs.ex`.
- `lagrange_kernel`: `Lagrange.Product.Upgrade` gets rename steps for the removed functions (test `engine_entry_test.exs`, `engine/FR-574/S3`).
- Engine `api.snapshot` and `surface.baseline`.

## Consumers

- Axonn: about 13 internal module names and every `Lagrange.Engine.*`
  `define` call outside the read list move to the facades; the upgrader
  rewrites the renames, the rest is a product edit. Cost: one review of
  the upgrader's notice. Escape hatch: none; the old names are the leak.
- Reelsberry: names `Lagrange.Engine.Artifact` once; it stays public.
  Cost: none.
- RESHER: none; it does not list the engine.
