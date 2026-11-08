# Flows

A flow is a module that `use`s `Lagrange.Engine.Flow` and declares a `flow`
section. Each step's body is a module implementing
`Lagrange.Engine.Flow.Step`.

```elixir
defmodule MyApp.Fanout do
  use Lagrange.Engine.Flow

  flow do
    step(:items, run: MyApp.Steps.Items, pure: true)

    map :each do
      over({:items, "items"})
      max_concurrency(2)
      step(:double, run: MyApp.Steps.Double)
    end

    step(:sum, run: MyApp.Steps.Sum)
  end
end

defmodule MyApp.Steps.Double do
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(state, _context), do: {:ok, %{"value" => state["item"] * 2}}
end
```

A flow with no `:model` step and no `model` section runs with no
conversation, takes no tenant model slot, and is named after its module
(`:fanout` here). A flow with a model step keeps the agent defaults. An
option the flow declares (`pipeline_name`, `conversation`, `capacity`)
wins over either.

## Steps

- `run(state, context)` answers `{:ok, map}`, `{:retry, reason}` or
  `{:error, reason}`. Nothing else.
- `state` has string keys: `"input"` is the run's input and each finished
  step's result sits under its name (`state["items"]`). A map child reads
  its item as `state["item"]`; the join reads the children's results as a
  list under the map's name.
- `context` is `Lagrange.Engine.Flow.Context`: `run_id`, `step`, `attempt`,
  `item`, `scope`, `now`, `started_at`. Read time from `context.now`, not
  the system clock, so tests can move it.
- A step retries up to `attempts` (default 3). `{:error, reason}` fails
  for good and compensates the steps before it.
- `next:` defaults to the following step; `next: :complete` ends the run.

## Step options

- `label:` and `description:` are the words a person sees for the step;
  without `label:` the step reads as its name in words (`:send_receipt`
  reads "Send receipt"). `shared?: true` lets another pipeline declare the
  same name with the same words. Every step kind takes them.
- `executor:` `:model`, `{:tool, name}` or `{:action, resource, action}`
  for an Ash generic action run in the run's tenant.
- `pure: true` runs in its chain's job, unrecorded until the chain ends.
  A pure step has no `compensate`.
- `compensate: Module` whose `compensate(result, context)` undoes the
  step. It answers `:ok` or a step result.
- A run whose person left fails with `"actor_unavailable"` and undoes
  nothing: its failure detail names the finished steps with a
  `compensate` under `"compensation_pending"`. A member of the tenant undoes
  them, once, with `Lagrange.Engine.compensate_run(run_id, scope: scope)`;
  `context.scope` is that member's (`engine/FR-571`).
- `requires:` `(state, context)` before the body, `ensures:`
  `(result, state)` after `{:ok, map}`, `invariant:` `(state, context)`
  once the result is in the state. Each is `{module, function}` or a
  remote capture and returns a boolean.
- `outcomes:` the paths the step takes (`:ok`, `{:retry, r}`,
  `{:error, r}`), each covered by an example, or `untested: "reason"`.

## Other step kinds

- `map name` with `over {step, key}` and `max_concurrency` (default 4):
  one child per item, joined once.
- `wait name` with `until: {m, f}` called as `(state, context)`, or
  `on: {:signal, name} | {:timer, ms}`; `every` (ms, default 60 000),
  `deadline` (ms, or `{m, f}` answering a `DateTime` once when the wait
  begins) and `on_deadline: step`. A job step's `deadline` takes the same.
- `branch name, when: [step: {m, f}], else: step`: the first arm that
  holds wins.
- `flow name, Module` starts a child run on this run's input;
  `parent: :cancel` (default) or `:detach`.

## Running

Start a run with `Lagrange.Engine.Flow.start(flow, input, scope: scope)`
and signal it with `Lagrange.Engine.Flow.signal(run_id, name, payload,
scope: scope)`; never name `Lagrange.Engine.Flow.Runner`. A test that
performs or lists a run's jobs names the worker as `Lagrange.Engine.Flow.worker/0`. A flow's
steps become its stages and roles, each role carrying its step's words.
A flow needs no `roles` block; a step that declares words and also has a
`roles` entry of its name fails to compile. A flow that declares no route
gets one named after it, starting at its first step.
