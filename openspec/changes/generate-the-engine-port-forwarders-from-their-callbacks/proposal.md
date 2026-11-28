## Why

The engine reaches the platform through six ports, each a behaviour whose module also forwards every callback to the implementation bound for the calling process: `Lagrange.Engine.Harness`, `Meter`, `Models`, `Store`, `Tenants` and `Workspace`. Each forwarder is written by hand, 128 of them for 128 callbacks, and each module repeats the same private helper:

- `defp call(callback, args), do: Lagrange.Engine.Binding.call(:workspace, callback, args)` (`packages/lagrange_engine/lib/lagrange/engine/workspace.ex:165`), and the same line at `packages/lagrange_engine/lib/lagrange/engine/harness.ex:68`, `packages/lagrange_engine/lib/lagrange/engine/meter.ex:51`, `packages/lagrange_engine/lib/lagrange/engine/models.ex:45`, `packages/lagrange_engine/lib/lagrange/engine/store.ex:62` and `packages/lagrange_engine/lib/lagrange/engine/tenants.ex:48`.
- `Workspace` alone declares 41 callbacks and 41 forwarders (`packages/lagrange_engine/lib/lagrange/engine/workspace.ex:17-71` and `:83-163`).

A callback added without its forwarder, or a forwarder naming the wrong atom, compiles; the engine then raises `UndefinedFunctionError` on that call, or calls another callback, in the middle of a run.

A few functions are not plain forwarders and stay written by hand: those with a default argument (`git/3` at `packages/lagrange_engine/lib/lagrange/engine/workspace.ex:92`, `Store.put_stream/4` at `packages/lagrange_engine/lib/lagrange/engine/store.ex:46`), the renamed `get_project/1`, which forwards callback `project/1` (`packages/lagrange_engine/lib/lagrange/engine/workspace.ex:107`) because `project/0` names the project resource, and the helpers that forward nothing (`Models.silence_ms/0`, `Meter.consumption/0`).

## What Changes

- `use Lagrange.Engine.Binding, port: key, except: [...]` generates, before the module compiles, one public function per callback that the module does not define itself and `except:` does not name, calling `Binding.call(key, callback, args)` as the hand-written ones do, inside the same `[:lagrange, :port, key, callback]` span.
- The six ports use it. Their one-line forwarders and private `call/2` go; the hand-written functions above stay and call `Binding.call/3` themselves; `Workspace` names `except: [project: 1]`.
- A forwarder's `@doc` moves onto its callback, where an implementer reads it.
- The conformance test's source scan (`packages/lagrange_engine/test/promoted/derive_surface_tests_from_declarations/port_conformance_test.exs:26-30`) reads a port from `use Lagrange.Engine.Binding, port: :key` as it reads `Binding.call(:key`, so no port drops out of its check.

## Non-Goals

- Splitting `Workspace` into smaller ports. Its callers and the hosting adapter would all change; this change moves no callback.
- The hosting chain of delegates (`PlatformPort`, `Lagrange.Hosting`, `Interface`).
- `Lagrange.Engine.Clock`, which binds through its own module.

## Impact

- `packages/lagrange_engine`: `binding.ex` gains `__using__/1`; `harness.ex`, `meter.ex`, `models.ex`, `store.ex`, `tenants.ex`, `workspace.ex` lose their forwarders; two new tests; `port_conformance_test.exs`.
- `packages/lagrange_engine/api.snapshot` stays the same: every public function keeps its name and arity.

## Consumers

- RESHER: its `config/config.exs` binds no engine port, as it does not list `lagrange_engine` today; nothing changes.
  Cost: none.
  Escape hatch: none needed.
- Axonn: binds the ports through `config :lagrange_engine, Lagrange.Engine` and the hosting default, and calls the same functions with the same arities.
  Cost: none, no call change.
  Escape hatch: none needed.
