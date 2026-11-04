## Why

A product's `mix.exs` repeats dependencies that Lagrange's packages already declare. When a package moves its pin, the product's copy stays behind. On 2026-11-03 the bump to the `ex_sandbox` fix in Axonn failed with "Dependencies have diverged": a root package's `override: true` spec met the product's older one. Across Reelsberry and Axonn, 60 dependencies are declared on both sides. Six of them are pinned (`assent`, `ex_sandbox`, `gatehouse`, `live_optimistic`, `lucide`, `muontrap`). The fix is that a product does not manage Lagrange's dependencies, and a gate that holds it there.

## What Changes

- `lagrange_gen` gains `LagrangeGen.RestatedDeps`, which reads the product's `mix.exs` and `apps/*/mix.exs` and the Lagrange packages' `mix.exs` without evaluating them, and lists each dependency the product restates.
- `LagrangeGen.RestatedDeps.Check` is a gate step. It fails on a restated pin and reports a restated hex range. A module attribute turns the hex tier into a failure later, with no rewrite.
- `mix lagrange.upgrade` runs the same check against the new ref's packages before it moves the pin. A restated pin stops it with nothing written, and the message names each line.
- `mix lagrange_gen.install` and a generated app's `.gatehouse.exs` name the step. The kernel's upgrade adds it to an existing product's `precommit`.
- The pin-rewrite approach drafted first is dropped.
- `mix gatehouse.fix` run by name reruns in the environment the project prefers for `precommit`, and its fixes get that `MIX_ENV`. Run in `dev`, `deps.unlock --unused` dropped the locks of test-only dependencies that arrive through the Lagrange test kits.

## Non-Goals

- No edit to a product repository. Each product deletes its lines and takes the gate at its next pin.
- No automatic deletion of a restated line. The product may call the app, and only the product knows whether `extra_applications` needs it.
- The hex tier does not fail yet. Turning it on is a one-line change once the products are clean.

## Impact

- Consumers: `apps/reelsberry/mix.exs` in Reelsberry, with 2 restated pins and 12 hex ranges, and Axonn's `apps/axonn/mix.exs`, `apps/axonn_admin/mix.exs` and `apps/axonn_web/mix.exs`, with 6 pins and 67 hex ranges, measured read-only at their current trees.
- Cost: one parse of each `mix.exs` per gate run.
- Escape hatch: a product leaves the step out of its `.gatehouse.exs`; `mix lagrange.upgrade` then still stops on a pin.
- `packages/lagrange_gen`: the new modules, `mix lagrange.upgrade`, `mix lagrange_gen.install` and `priv/base/.gatehouse.exs`.
- `packages/gatehouse`: `Gatehouse.Gates.fix_env/2`, `mix gatehouse.fix` and the fixes' environment.
- `packages/lagrange_kernel`: `Lagrange.Product.Upgrade.gate_restated_deps/1` and its step in `mix lagrange_kernel.upgrade`.
- Specs: new `platform/FR-105`, modified `verification/FR-066`.
- The bump that first takes this runs the old upgrade task, so a restated pin shows up there as a failed `restated deps` step in `precommit`.
