## 1. Held and free tasks (`verification/FR-9123`)

- [x] 1.1 Write `verification/FR-9123/S1` to `S3` in `packages/gatehouse_openspec/test/gatehouse/open_spec/dependency_held_test.exs`; then add `Gatehouse.OpenSpec.DependencyMet.held/4`, the roadmap rows' `held` and `free`, `Gatehouse.OpenSpec.Ready.held/2`, and count a change waiting in `Gatehouse.OpenSpec.Chains` only when it has no free task, printing the unmet edges, those holding a task and the tasks held. {tokens: 30000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/chains.ex -- every change with an unmet dependency counted waiting, free task or not.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/dependency_held_test.exs -- `verification/FR-9123/S3` (waiting share 33 and 82 instead of 27).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/dependency_met.ex -- a module an open task of the dependency names no longer holds a task naming it.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/dependency_held_test.exs -- `verification/FR-9123/S1` (1.3 on `App.Ledger` free).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/dependency_met.ex -- a dependency whose open task names no path read as a known write set.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/dependency_held_test.exs -- `verification/FR-9123/S2` (D's 1.1 free).
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec` green.

## 2. The loop runs the free tasks (`coding-loop/FR-2104`)

- [x] 2.1 Write `coding-loop/FR-2104/S1` to `S3` in `packages/lagrange_loop/test/lagrange/loop/held_task_start_test.exs`; then let `Lagrange.Loop.Watch` start an approved change with a free task, let `Lagrange.Loop.Tasks.pick/3` skip a task held by a dependency outside `:line`, and pass the loop's changes as `:line` from the runner. The dependent of `packages/lagrange_loop/test/lagrange/loop/line_test.exs` "a dependent starts on its dependency's queued head" now extends its dependency's file, so it is held as that test needs. {tokens: 25000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the start split takes only rows with no unmet dependency, free task or not.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/held_task_start_test.exs -- `coding-loop/FR-2104/S1` (c not started).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tasks.ex -- `:line` ignored, a dependency in the loop's own line holds.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/held_task_start_test.exs -- `coding-loop/FR-2104/S2` (1.2 skipped).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/held_task_start_test.exs test/lagrange/loop/line_test.exs test/lagrange/loop/line_affinity_test.exs test/lagrange/loop/watch_test.exs` green.

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix format`, `openspec validate hold-only-the-tasks-a-dependency-touches --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and the precommit gate. Verify each exits 0. {tokens: 10000}
