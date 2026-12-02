## 1. Measure

- [ ] 1.1 List every product reference to the four modules with `mix gatehouse.tier --consumers` in Axonn and Reelsberry. Verify: the table of files and call shapes is in this change. {no-behavior: a recorded list}

## 2. Public entry points

- [x] 2.1 Add `Lagrange.Platform.verify/0` delegating to the boot check and each extension's `:boot` callback. Verify: a test with a fixture extension whose `:boot` fails sees the failure in the result.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_application.ex -- `boot/1` returns `[]` for any value `boot/0` returns
  Caught-by: packages/lagrange_kernel/test/lagrange/platform/verify_test.exs -- "an extension whose boot fails is in the result, and the others are not"
  Not run: the test and the fault injection, which the lane brief (no-check mode) forbids; the orchestrator runs them.
- [x] 2.2 Add `Lagrange.Product.channels/1` with the unfiltered option. Verify: a test asserts the unfiltered list holds a channel the default list hides.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product.ex -- `channels/2` filters by availability even with `all: true`
  Caught-by: packages/lagrange_kernel/test/lagrange/product/channels_test.exs -- "the default list hides an unavailable channel and `all: true` holds it"
  Built as: `Lagrange.Product.channels(product, all: true)`; the availability filter moved there from `Lagrange.Product.Declaration`, which now calls it.
  Not run: the test and the fault injection, which the lane brief (no-check mode) forbids; the orchestrator runs them.
- [x] 2.3 Add `Lagrange.Platform.Release.template_files/0` and `Lagrange.Engine.Runs.reconcile/1`. Verify: each returns what the internal call returns, asserted by a test that calls both.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/runs.ex -- `reconcile/1` builds the job without inserting it
  Caught-by: packages/lagrange_engine/test/lagrange/engine/runs_test.exs -- "reconcile/1 enqueues the reconcile job"
  Built as: `Lagrange.Engine.Runs` (new, tier `:public`, exported from the Engine context in `ops/contexts.exs`) and a `defdelegate` in `Lagrange.Platform.Release`; both have `api.snapshot` rows.
  Not run: the test and the fault injection, which the lane brief (no-check mode) forbids; the orchestrator runs them.
- [ ] 2.4 Tag all four internal, add the `api.snapshot` rows and one changelog entry. Verify: `mix gatehouse.api` and the tier gate pass.
  Partly built: the `api.snapshot` rows of the four entry points (tasks 2.1 to 2.3) and one changelog entry in `lagrange_kernel` and one in `lagrange_engine`.
  Open: not tagged. `Lagrange.Platform.Application`, `Lagrange.Product.Info`, `Lagrange.Platform.Release.Template` and `Lagrange.Engine.Workers.RunReconcileWorker` are tier `:public` with snapshot rows and callers in other Lagrange packages; tagging the modules internal removes published functions besides the four calls, and the proposal promises the old calls keep working for one release. Recommended: tag only the replaced functions `@doc false` or `@deprecated` now and the modules internal when the compat window expires; the question is in the lane's hand-back.

## 3. Callers

- [x] 3.1 Add the upgrader step rewriting the four call shapes. Verify: on a copy of Axonn, `mix compile --warnings-as-errors` passes and the named internal count falls by the measured amount.
  Built as: step `b3e57c84` of `mix lagrange_kernel.upgrade`. It rewrites `Lagrange.Product.Info.channels(p)` into `Lagrange.Product.channels(p, all: true)` and `Lagrange.Platform.Release.Template.files()` into `Lagrange.Platform.Release.template_files()`. `Platform.Application.verify!/0` and `RunReconcileWorker.new/1,2` get a notice instead: `verify/0` answers a list where `verify!/0` raised, and the worker is enqueued in a pipe, so a rewrite would change what the caller does. `Upgrade.rename_call/4` takes `{module, function, extra_args}` for the appended `all: true`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/upgrade.ex -- `rename_call/4` drops `extra`
  Caught-by: packages/lagrange_kernel/test/mix/tasks/public_replacements_upgrade_test.exs -- "the channel and template calls move to the public ones, and the other two are named"
  Not run: the test, the fault injection and the Axonn compile, which the lane brief (no-check mode) forbids; Axonn `main` calls none of the four today (read-only grep), so the internal count may not fall there.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate name-public-replacements-for-the-internals-products-use --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
