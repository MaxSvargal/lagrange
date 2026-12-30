## 1. The `deps compile` row (`testing/FR-2053`)

- [x] 1.1 Write `testing/FR-2053/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gates_deps_compile_test.exs`, {tier: standard}
  with a fixture `_build` whose manifests are touched before and after a VM start set through a `Gatehouse.Config`
  override. Then the row, its five names and its `gate_step` fields in `Gatehouse.Gates`. {tokens: 30000}
  Verify: `mix test packages/gatehouse/test/gatehouse/gates_deps_compile_test.exs` passes.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/deps_compile.ex -- compare manifests with the gate's start instead of the VM's
  Caught-by: packages/gatehouse/test/gatehouse/gates_deps_compile_test.exs -- "recompiled apps are counted and named" (testing/FR-2053/S2)
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/deps_compile.ex -- count an app whose manifest predates the start
  Caught-by: packages/gatehouse/test/gatehouse/gates_deps_compile_test.exs -- "a warm build shows zero" (testing/FR-2053/S1)

## 2. The finding (`testing/FR-2054`)

- [x] 2.1 Write `testing/FR-2054/S1` and `S2` first in the same file, then read `_build/.gatehouse-clone`, compare its {tier: standard}
  lock hash with the tree's `mix.lock` and warn the row for `deps/` apps only. {tokens: 20000}
  Verify: `mix test packages/gatehouse/test/gatehouse/gates_deps_compile_test.exs` passes.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/deps_compile.ex -- warn on path packages too
  Caught-by: packages/gatehouse/test/gatehouse/gates_deps_compile_test.exs -- "a changed lock or a path package is not a finding" (testing/FR-2054/S2)
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- let the warned row fail the verdict
  Caught-by: packages/gatehouse/test/gatehouse/gates_deps_compile_test.exs -- "a dependency recompiled on a cloned build" (testing/FR-2054/S1)

## 3. Confirm on 217

- [ ] 3.1 {no-behavior: a measurement} After the change reaches 217, read a day of loop precommit logs and record the {tier: standard}
  `deps compile` rows: how many warned, which apps, which sources. Needs host 217 (read-only ssh). {tokens: 10000}
  Verify: the record is in this file under the task, with the log names it read.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs} Run `mix precommit`, `mix openspec.check` and `openspec validate {tier: standard} {tier: gate}
  count-dependency-recompiles-in-every-gate --strict`. Verify each exits 0. {tokens: 10000}
