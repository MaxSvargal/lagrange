## Why

After `state-the-public-surface`, untagged modules count as internal, yet products still name several by need. Axonn and Reelsberry call them from `lib`, boot code and tasks because no public module does the same job:

- `Lagrange.Platform.Application.verify!/0`, which also runs the extensions' `:boot` callbacks.
- `Lagrange.Product.Info`, read for an unfiltered channel list.
- `Lagrange.Platform.Release.Template.files/0`, read to find the release template files.
- `Lagrange.Engine.Workers.RunReconcileWorker`, enqueued by a product to reconcile runs.

Each named internal reference counts against a product's ceiling, and each breaks without a changelog entry when the platform moves it. The run-related internals (`Flow.Runner`, `Workers.StageWorker`, `Admission`, `Run.Request.Refused`) are handled in `run-a-flow-through-one-deep-interface`.

## What Changes

- **A public boot check.** `Lagrange.Platform.verify/0` (tier `:public`) runs what `Application.verify!/0` runs, including each extension's `:boot` callback, and returns a list of failures. A product's start-up and `mix lagrange.doctor` call it.
- **A public product description.** `Lagrange.Product.channels/1` returns the channel list, with an option for the unfiltered list, over `Lagrange.Product.Info`.
- **A public template listing.** `Lagrange.Platform.Release.template_files/0` returns the same list as `Template.files/0`.
- **A public reconcile.** `Lagrange.Engine.Runs.reconcile/1` enqueues the reconcile job, so a product never names the worker.
- Each old module is tagged internal, and the upgrader rewrites the call sites. **BREAKING** for a product that names them, with one changelog entry.

## Non-Goals

- Changing what any of the four does. The new functions delegate to them.
- The run internals, which belong to `run-a-flow-through-one-deep-interface`.
- Resetting product ceilings, which `state-the-public-surface` task 4.2 does.

## Impact

- `lagrange_kernel`, `lagrange_platform` and `lagrange_engine`: four public entry points with `api.snapshot` rows.
- The upgrader, and the changelog of each package.
- Capability: `platform`.

## Consumers

- `apps/axonn/lib/axonn/application.ex` in Axonn, which calls `verify!/0` and reads `Product.Info` and `Template.files/0`.
  Cost: the upgrader rewrites four call shapes.
  Escape hatch: the old modules keep working for one release behind a compat window that expires by date (`expire-compat-packages-in-one-change`).
- Reelsberry's release tasks, which read the template files and enqueue the reconcile worker.
  Cost: the same rewrite.
  Escape hatch: the same window.
