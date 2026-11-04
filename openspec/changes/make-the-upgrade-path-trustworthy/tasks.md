## 1. One package set

- [ ] 1.1 Add `LagrangeGen.RestatedDeps.framework/2` with its reader, seeded from parsed declarations. Verify: `platform/FR-131/S1` and `S2` in `packages/lagrange_gen/test/lagrange_gen/restated_deps_test.exs`, oracle no finding for the comment-only `lagrange_admin_kit` and a blocking finding owned by `live_optimistic`.
- [ ] 1.2 Move the gate step and the upgrade's pre-check onto it, and make `packages/1` in the task `Map.keys/1` of the same map, deleting the regex. Verify: `platform/FR-131/S3` as a `stream_data` property over generated product and package dependency tables, materialized as a fixture git repo and its resolved directories, oracle equal findings from `LagrangeGen.RestatedDeps.Check.findings/1` and the task's pre-check.
- [ ] 1.3 Run the new rule read-only over Reelsberry's and Axonn's current trees. Verify: Reelsberry has no `phoenix_live_dashboard` finding, and every other finding matches what the gate step prints today.

## 2. The hand-off

- [ ] 2.1 Add `--handed-off`: the child skips the pin step and leaves the restore to its parent. Verify: the `--from` rerun test in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs` still passes, and a new test runs the task with `--handed-off` and a failing upgrader, oracle `mix.exs` left at the new ref.
- [ ] 2.2 Hand off from the parent after `deps.get` when the pin moves and the new ref's task accepts the flag, and restore on the child's failure. Verify: `platform/FR-130/S1` and `S2` in the same file, over a fixture framework whose new ref's `lagrange.upgrade` adds a step, oracle that step's result in one run's output and the old ref in `mix.exs`, `mix.lock` and `deps/lagrange` after a failing upgrader.
- [ ] 2.3 Merge the child's JSON steps into the parent's report. Verify: `platform/FR-130/S3`, oracle one JSON document from `pin` to `message`.
- [ ] 2.4 Keep a bump to a ref without the flag in one VM. Verify: the existing pin-bump tests, whose fixture framework ships no `lagrange.upgrade`, pass unchanged.
- [ ] 2.5 Rewrite the moduledoc's sentence about running from the pinned framework (`lagrange.upgrade.ex:32`) to name the hand-off and `platform/FR-130`. Verify: `mix docs.rules` passes and the moduledoc no longer says a fix applies one bump late.

## 3. The fetch step

- [ ] 3.1 Confirm on a fixture product that a dependency's Mix task cannot run before Mix's dependency check when a locked dependency is missing. Verify: the recorded command and its output under this task. If it can run, move D3's step into a `gatehouse` task and update design.md before 3.2.
- [ ] 3.2 Add `fetch_locked/1` and the three alias entries to `packages/lagrange_gen/priv/base/mix.exs.eex`. Verify: `testing/FR-1009/S1` and `S2` in `packages/lagrange_gen/test/lagrange_gen/fetch_locked_test.exs`, over a fixture product whose only `lazy_html` is a path package's `only: :test` dependency, oracle a passing first `mix test` after a `dev` fetch, and no `deps.get` line on a complete checkout. Re-record the generator's goldens.
- [ ] 3.3 Add the kernel's upgrade step that writes the function and prefixes the aliases, keyed to the commit of 3.2. Verify: `testing/FR-1009/S3` in `packages/lagrange_kernel/test/lagrange/product/upgrade_gate_test.exs`, oracle each alias starting with the step and a second run with no diff.
