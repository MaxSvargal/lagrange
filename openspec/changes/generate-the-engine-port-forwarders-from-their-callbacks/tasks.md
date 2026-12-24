## 1. One generator

- [ ] 1.1 Write a test first in `packages/lagrange_engine/test/lagrange/engine/binding_forwarders_test.exs`: a test port declaring three callbacks, one with a hand-written forwarder carrying a default argument and one named in `except:`, uses `Lagrange.Engine.Binding`; with a recording module bound to its key, the generated forwarder reaches the bound callback with the same arguments inside a `[:lagrange, :port, key, callback]` span, the hand-written one is kept, and the excepted callback has no function. It is red because `Lagrange.Engine.Binding` has no `__using__/1`. Then add `__using__/1` and its `__before_compile__/1`. Verify `cd packages/lagrange_engine && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/engine/binding_forwarders_test.exs`. {tokens: 30000}
  Fault-injection plan: pass the arguments reversed in the generated body; the bound module receives them in the wrong order and the case fails.
  Caught-by: `packages/lagrange_engine/test/lagrange/engine/binding_forwarders_test.exs`.

## 2. The six ports

- [ ] 2.1 Write the characterization test first in `packages/lagrange_engine/test/lagrange/engine/port_forwarders_test.exs`, green on today's hand-written forwarders: for each of `Harness`, `Meter`, `Models`, `Store`, `Tenants` and `Workspace`, every callback has a public function of its name and arity on the port (`project/1` as `get_project/1`), and calling it with a recording module bound to the port's key reaches that callback with the same arguments. Then move the six ports onto `use Lagrange.Engine.Binding`, keeping the hand-written functions the proposal names, move each forwarder's `@doc` onto its callback, and make `bound_ports/0` in `packages/lagrange_engine/test/promoted/derive_surface_tests_from_declarations/port_conformance_test.exs` read `use Lagrange.Engine.Binding, port: :key`. Verify the new test, `port_conformance_test.exs`, the `lagrange_engine` suite with `cd packages/lagrange_engine && MIX_DEPS_PATH="$PWD/../../deps" mix test`, and, in the same directory, `MIX_DEPS_PATH="$PWD/../../deps" mix gatehouse.api` showing `api.snapshot` unchanged. {no-behavior: `packages/lagrange_engine/test/lagrange/engine/port_forwarders_test.exs` and `packages/lagrange_engine/api.snapshot` pin every forwarder before the move} {tokens: 45000} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.task_commit generate-the-engine-port-forwarders-from-their-callbacks --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000} {tier: standard}
