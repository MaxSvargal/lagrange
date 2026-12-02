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

## 3. Callers

- [ ] 3.1 Add the upgrader step rewriting the four call shapes. Verify: on a copy of Axonn, `mix compile --warnings-as-errors` passes and the named internal count falls by the measured amount.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate name-public-replacements-for-the-internals-products-use --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
