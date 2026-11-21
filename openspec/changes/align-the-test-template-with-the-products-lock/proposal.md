## Why

`Template.build/3` compiles the test database template against `deps/lagrange/mix.lock`, while the product resolves its own `mix.lock`. When `ash` or `boundary` differ between the two, the template is built from other versions than the ones the product tests run on, and the product's `mix test` breaks (Axonn, 2026-11-08). The failure names a compile or migration error, not the lock mismatch, so the cause is hard to see. The canary showed the same shape for Reelsberry: its suite stopped building its test database template on a lock mismatch (`run-the-products-suites-in-the-canary`, task 3.1).

A second oddity rides along: the kernel's `dev/standalone` migration `20261025000000` ends up in the product's template. A product has no standalone dev schema, so the template carries a table it never uses.

## What Changes

- **Build against the product's lock.** `Template.build/3` resolves from the product's `mix.lock`. If the product's lock and `deps/lagrange/mix.lock` disagree on `ash` or `boundary`, the failure line names both versions and the fix.
- **A check that fails early.** A precommit step in the product compares the two locks for the packages the template compiles and fails with the `mix deps.update` or the pin move that aligns them.
- **Explain the standalone migration.** A task finds out why `dev/standalone` migration `20261025000000` reaches the template, and either excludes it or records why it must stay.

## Non-Goals

- Making Lagrange and a product share a lock file. Each keeps its own.
- Pinning every dependency. Only the packages the template compiles are compared.
- Changing the migration itself before the finding is recorded.

## Impact

- `lagrange_kernel`: `Lagrange.Platform.Release.Template.build/3` and its failure text.
- A product precommit step, shipped with the gate tooling.
- Capability: `testing`.

## Consumers

- `packages/lagrange_kernel/lib/lagrange/platform_release_template.ex` (`Lagrange.Platform.Release.Template`), called by every product's `test_helper.exs`.
  Cost: one lock read per build.
  Escape hatch: `LAGRANGE_TEMPLATE_LOCK=deps` restores the old source for a run.
- Axonn and Reelsberry `mix test`.
  Cost: a drift now fails at precommit instead of at the first test.
  Escape hatch: the step names the exact `mix deps.update` that clears it.

## Reproduction

The build runs `mix` in `packages/lagrange_kernel` with the product's `MIX_DEPS_PATH`, and that package's `mix.exs` resolves `lockfile: ../../mix.lock`, which under `deps/lagrange` is Lagrange's lock. The product's `deps/` holds the versions its own lock chose.

Recorded failure (Reelsberry, 2026-11-21, the lane that opened this change): the product's lock had `ash 3.37.2` and `boundary 0.12.0`; `deps/lagrange/mix.lock` had `ash 3.37.7` and `boundary 0.10.4`. `mix test` stopped in `test_helper.exs` while building the template, before any test ran, with a dependency lock mismatch and no word about which package or which lock. A scratch-product run with `ash` one patch apart was not made; the recorded run stands for task 1.1.
