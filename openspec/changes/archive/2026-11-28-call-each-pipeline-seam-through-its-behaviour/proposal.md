## Why

A pipeline names five product seams, and every callback of each is optional: `Lagrange.Engine.Lifecycle` (`packages/lagrange_engine/lib/lagrange/engine/lifecycle.ex:74`), `Restorable` (`packages/lagrange_engine/lib/lagrange/engine/restorable.ex:17`), `PromptSource` (`packages/lagrange_engine/lib/lagrange/engine/prompt_source.ex:65`), `ProfileSource` (`packages/lagrange_engine/lib/lagrange/engine/profile_source.ex:20`) and `Observer` (`packages/lagrange_engine/lib/lagrange/engine/observer.ex:32`). The engine reaches them through `Lagrange.Engine.Pipelines.call(seam, :callback, args, default)` (`packages/lagrange_engine/lib/lagrange/engine/pipelines.ex:421`), which applies the callback when the module exports it and answers `default` otherwise.

- The callback is an atom and the default a literal at each call site: 29 sites in 15 files, such as `packages/lagrange_engine/lib/lagrange/engine/fork.ex:108`, `packages/lagrange_engine/lib/lagrange/engine/pause.ex:238` and `packages/lagrange_engine/lib/lagrange/engine/profiles/defaults.ex:181`, and two more inside `Pipelines.declared_inputs/3` (`packages/lagrange_engine/lib/lagrange/engine/pipelines.ex:374`).
- A misspelt callback or a wrong arity compiles, and the run silently takes the default: a fork that links nothing, a pause that parks nothing.
- One callback's default is written twice: `on_fork` at `packages/lagrange_engine/lib/lagrange/engine/fork.ex:108` and `packages/lagrange_engine/lib/lagrange/engine/retry.ex:169`.

The engine already has the shape that fixes this for tools: `Lagrange.Engine.Tool.deterministic?/1` (`packages/lagrange_engine/lib/lagrange/engine/tool.ex:50`) takes the implementing module and holds the default beside the callback.

## What Changes

- Each of the five behaviour modules gains one function per callback the engine calls, taking the seam module (or `nil`) first, then the callback's arguments, and answering the callback's result or the default its call sites pass today. Each is `@doc false` and goes through `Pipelines.call/4`.
- Each of the 29 sites and the two reads in `declared_inputs/3` calls that function, so a misspelt name is an undefined-function warning, which the gate refuses.
- The product's contract is unchanged: a seam module keeps `@behaviour` and the callbacks it defines, and the engine calls each with the same arguments and the same default.

## Non-Goals

- `use` with overridable default implementations. A product's seam module would have to add `use` or break at run time; this change needs nothing from it.
- Removing `Pipelines.call/4`. It is public in `packages/lagrange_engine/api.snapshot` and a product may call it.
- Dispatch functions for `start_held_brief/2` and `send_held_brief_now/5`, which the engine never calls.
- Optional callbacks of `Check` and `Tool`, drafted in `call-the-optional-check-and-tool-callbacks-through-their-behaviours`; `flow/runner.ex`, rewritten by `keep-the-flow-runner-to-its-step-walk`.

## Impact

- `packages/lagrange_engine`: `lifecycle.ex`, `restorable.ex`, `prompt_source.ex`, `profile_source.ex`, `observer.ex`; the call sites in `atlas.ex`, `atlas/live.ex`, `changes/tell_phase_of_expiry.ex`, `conversation.ex`, `fork.ex`, `gates.ex`, `pause.ex`, `pipelines.ex`, `profiles/defaults.ex`, `prompt.ex`, `prompt/subject.ex`, `restore.ex`, `retry.ex`, `size.ex`, `stage_tools.ex`, `teardown.ex`; a new test.

## Consumers

- RESHER: its `config/config.exs` binds no engine port and it declares no pipeline, as it does not list `lagrange_engine` today; nothing changes.
  Cost: none.
  Escape hatch: none needed.
- Axonn: its pipelines name `lifecycle`, `prompt`, `profile` and `observe` modules, and the engine calls each callback with the same arguments and the same default as today.
  Cost: none, no change to a seam module.
  Escape hatch: none needed.
