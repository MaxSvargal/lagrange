## Why

`mix lagrange_kernel.upgrade` carries every step it ever shipped: 24 steps keyed to 19 framework commits dated 2026-10-29 to 2026-11-21 (`packages/lagrange_kernel/lib/mix/tasks/lagrange_kernel.upgrade.ex:177-455`), and the codemods only they call, `Lagrange.Product.Upgrade.Layout` (744 lines), `Connection` (728) and `RootPin` (142) (`packages/lagrange_kernel/lib/lagrange/product/upgrade/`). `Lagrange.Product.Upgrade.run/5` runs a step only when its commit lies between the product's two refs (`packages/lagrange_kernel/lib/lagrange/product/upgrade.ex:32-43`), so a product whose pin already holds a step's commit never runs it again. Both products bumped their pins past these commits, yet each step, its codemod and its test are still compiled, tested and kept green against every later change to the kernel.

Nothing says when a step may go. `point-every-package-edge-downward` lists expiring old steps as a later change, and `split-the-upgrade-step-interface-from-the-kernels-steps` moves the kernel's steps into `Lagrange.Product.Upgrade.Kernel` so they can be deleted alone. `expire-compat-packages-in-one-change` still has both products to run its step, the move off `lagrange_platform` (`platform/FR-125`); the floor may pass that step only after both have.

Deleting steps has one user-visible risk: a product still pinned below them would bump past the steps it needs, and `run/5` would leave its sources half-renamed with no word. A ref git cannot place counts as between today (`packages/lagrange_kernel/lib/lagrange/product/upgrade.ex:1111-1118`), which only works while every step is still present.

The owner decided on 2026-11-28 that a product below the floor is stopped before it writes and told the two commands, not crossed in two hops automatically.

## What Changes

- The framework records one upgrade floor, `packages/lagrange_kernel/upgrade_floor`: a commit and its date. The kernel's steps whose commit the floor holds are deleted, with the helpers, codemod modules and tests only they reach.
- `run/5` reads the floor at the `to` ref. When the product's `from` does not hold it, every package upgrader stops before it writes, naming the product's ref, the floor and its date, and the two commands that cross it: `mix lagrange.upgrade FLOOR`, then `mix lagrange.upgrade TO`. `mix lagrange.upgrade` already puts `mix.exs`, `mix.lock` and `deps/lagrange` back when an upgrader fails (`platform/FR-090`), so the product is left as it was.
- A `from` git cannot place runs as today, with a notice naming the floor.

## Non-Goals

- The steps of `lagrange_billing`, `lagrange_storage` and `lagrange_web_kit` (one or two each). `drop-the-axonn-defaults-from-the-shell` edits the web kit's upgrader, and the billing and storage steps are the only callers of `move_config/3`, which the step interface keeps.
- Crossing the floor in one command. Running the floor ref's upgraders from a second checkout fetches and compiles the framework twice on every crossing.
- A gate that fails a step older than a window. Each later floor moves in its own change.

## Impact

- `packages/lagrange_kernel`: new `upgrade_floor`; `lib/lagrange/product/upgrade.ex` (`run/5`); `lib/lagrange/product/upgrade/kernel.ex` and `lib/mix/tasks/lagrange_kernel.upgrade.ex` lose the steps below the floor; `lib/lagrange/product/upgrade/{layout,connection,root_pin}.ex` and the other modules only those steps reach are deleted, with their tests; `api.snapshot`.
- `ops/baselines/old_names.tsv`: rows left covering no line.
- Products: none at or past the floor. A product below it is told how to cross and keeps its pin.

## Consumers

- RESHER: `mix.exs` pins the framework; at or past the floor its next `mix lagrange.upgrade` runs as before, and below it the bump stops before writing and names the two commands.
  Cost: one extra `mix lagrange.upgrade FLOOR` for a product pinned below the floor.
  Escape hatch: stay on the old pin, or run `mix lagrange.upgrade FLOOR` first, whose release still carries every step.
- Axonn: `apps/axonn/mix.exs` pins the framework, as above.
  Cost: none once its pin holds the floor.
  Escape hatch: as above.
