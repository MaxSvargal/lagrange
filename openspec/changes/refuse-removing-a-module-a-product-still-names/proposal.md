## Why

Two platform commits took modules away from products that still call
them, and both products' pin raises broke at compile (`## Evidence`):

- e4941c1f34 removed `LagrangeWeb.Shell.Live.Activity` from the web kit
  ("Axonn holds its own"; it does not).
- 87c2f44e84 (D8 of `make-the-test-kits-catch-a-products-faults`)
  stopped compiling `packages/lagrange_engine/test/support` in a product,
  which took `Lagrange.Engine.Test.Pipelines`, `EchoPipeline` and
  `PlatformGlue` away from Axonn's and Reelsberry's tests.

The push gate refuses a removed package a product still names
(`testing/FR-1043`, `Ops.Canary.removed/2` in `ops/lib/canary.ex:321`),
but not a removed module. The product builds moved to a host after the
landing (`run-the-product-canary-after-the-landing`), where a break is a
`warned` row found after main already holds it. So the break is found by
the product at its next pin raise, days later, by an agent who did not
make it.

## What Changes

- **A push to main that takes away a module a product still names is
  refused (`gates/FR-1583`).** When the pushed range drops a module that
  a product could reach (a `module` row of a package's `api.snapshot`, or
  a module a dependency build of a package compiled at the base and does
  not compile at the head, test kits and `test/support` included), the
  canary step reads each canary product's sources and refuses the push
  while one of them names the module, naming the product, the file and
  line, the module and the commit. It reads the sources and builds
  nothing, as `testing/FR-1043` does.

## Non-Goals

- Building the products before the push: `run-the-product-canary-after-the-landing`
  moved that after the landing, and this change keeps it there.
- Renamed modules the upgraders rewrite: `upgrade-a-product-that-does-not-compile-yet`
  applies the declared renames; a module an upgrader's rename covers is
  not refused.
- Removed functions of a kept module: `platform/FR-061` already asks for
  a `Breaking` entry.
- A test helper a product retires on its own: `ratchet-a-products-retired-test-helpers`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-1583`.

## Consumers

- `ops/lib/canary.ex`, whose `removed/2` the canary step of Lagrange's
  prepush runs (`ops/lib/gates.ex:298`), gains the module refusal.
- Axonn and Reelsberry: their tests that name
  `Lagrange.Engine.Test.EchoPipeline` and `Lagrange.Engine.Test.PlatformGlue`
  would have stopped the two landings that broke their pin raises.

Cost: one more refusal in the canary step, reusing its product fetch and
`Gatehouse.Graph.References`.
Escape hatch: a product module of the same name passes, and a module an
upgrader renames passes; the push lands once the product drops the call.

## Impact

- `ops/lib/canary.ex`: the removed-module set and the source read.
- `ops/lib/gates.ex`: the canary step's description and its fix line.

## Metric

`pin_raises_broken_by_a_removed_module`: product pin raises that fail to
compile on a module Lagrange removed or stopped compiling for products.
Two on 2026-12-04 (Axonn and Reelsberry to dad52d639b); target 0.

## Evidence

Dated 2026-12-04, read on Lagrange dad52d639b, Axonn `main` and
Reelsberry `main`.

| What | Where |
|---|---|
| `Live.Activity` removed, "Axonn holds its own" | Lagrange e4941c1f34 (2026-12-03), `packages/lagrange_web_kit/api.snapshot` drops `module LagrangeWeb.Shell.Live.Activity` |
| test/support no longer compiled in a product | Lagrange 87c2f44e84, `packages/lagrange_engine/mix.exs` `suite/1` |
| The modules still defined, now unreachable | `packages/lagrange_engine/test/support/fixtures/echo_pipeline.ex:1`, `packages/lagrange_engine/test/support/fixtures/pipelines.ex:1`, `packages/lagrange_engine/test/support/platform_glue.ex:1` |
| Axonn calls them | `axonn@8085629ae:apps/axonn/test/axonn/engine/stage_without_model_call_test.exs:7`, `axonn@8085629ae:apps/axonn/test/axonn/engine/pipelines_test.exs:13` |
| Reelsberry calls them | `reelsberry@5e370d53a:apps/reelsberry/test/test_helper.exs:5`, `reelsberry@5e370d53a:apps/reelsberry/test/support/studio_flows.ex:7` |
| Both pin raises broke at compile | Axonn and Reelsberry pin raises to dad52d639b |
| The gate refuses a removed package only | `ops/lib/canary.ex:313` to `:385` (`testing/FR-1043`) |
