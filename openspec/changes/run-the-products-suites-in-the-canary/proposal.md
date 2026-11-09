## Why

https://github.com/GravitinoUp/lagrange/pull/1 renamed env names, files and config keys that both products read, and merged on 2026-11-01 without either product's tests running against it. The canary ran and stopped early for both. Axonn's `precommit --all` failed at `openspec.ash.sync --check`, and a gate step that fails makes the steps that need it skip, so nothing after it ran. Reelsberry failed `deps.get` on a muontrap conflict, since fixed on its main. Neither was a failure of the rename, and both hid whether the rename broke a product.

Reading the products' gates turned up a second gap. Reelsberry's `precommit` has no test step, so even an `ok` canary line never meant its tests passed. The canary reports whether a product compiles and passes its own precommit, which is not the same as whether it still works.

## What Changes

- `deps.get` and `compile --warnings-as-errors` still stop a product, since nothing after them can run. `deps.get` also runs in the test env, where a Lagrange package's test-only dependencies are fetched.
- After a clean compile, `usage_rules.sync`, `precommit --all` and a new `test` step each run whatever the others did. A product's line names every failed step and prints the tail of each output.
- A product in `ops/canary.exs` may say `blocking: true`. A blocking product that fails, or that cannot be fetched, fails the canary step and the push. No product is blocking yet.

- **Every precommit step.** The canary missed `graph` failures in Axonn on 2026-11-08. A task finds why (a step the canary skips or a cached pass), and the canary runs every step a product's `precommit --all` runs, so a failure in any of them shows in the product's line.

## Non-Goals

- Making a product blocking now. Each turns blocking in its own one-line change once its canary has passed on a few pushes in a row.
- Reading each step of a product's gate from its ledger. The precommit failure already names its failed and skipped steps.
- Changing how a product's own gate skips steps after a failure. That is right for a product's author, and the canary works around it.

## Impact

- `lagrange_ops`: `Ops.Canary`, `mix lagrange.canary`'s moduledoc, `ops/test/canary_test.exs`.
- A push's canary takes as long as each product's suite on top of its precommit. The step already runs last and in parallel per product.
- A product's suite needs the services in its `services.env`. With them down the `test` step fails and is reported, as any other failure is.
- Capability: `testing`.
