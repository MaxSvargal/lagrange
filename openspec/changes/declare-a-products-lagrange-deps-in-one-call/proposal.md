## Why

A product author who adds a Lagrange package writes its checkout path and
its env by hand, and a plain `mix deps.get` can still leave the test stack
missing. Read on 2026-11-21:

- Axonn's root pin is a literal git dependency (`axonn@3c750c545:mix.exs:61-66`,
  `{:lagrange, git: ..., ref: "9233b445d...", manager: :make, app: false,
  compile: false}`), so `LAGRANGE_PATH` never reaches it
  (`platform/FR-271`). Reelsberry's is the same (`reelsberry:mix.exs:64-69`).
- Four Axonn `mix.exs` files compute the checkout in an attribute
  (`axonn@3c750c545:apps/axonn/mix.exs:4`, `axonn@3c750c545:apps/axonn_web/mix.exs:4`,
  `axonn@3c750c545:apps/axonn_admin/mix.exs:4`, `axonn@3c750c545:ops/mix.exs:4`), and 22 dependency lines
  repeat `env: Mix.env()` (12 in `axonn@3c750c545:apps/axonn`, 4 each in `axonn_web` and
  `axonn_admin`, 2 at the root). Leaving it out gives Mix's "different
  specs" error (Axonn commit 3eb6509ac, 2026-11-19). Reelsberry repeats it
  8 times.
- `axonn@3c750c545:apps/axonn/mix.exs:64-65` declares `igniter` with the comment "Lagrange
  declares it `optional:`; without it `gatehouse` fails to compile under
  `:test`" (`packages/gatehouse/mix.exs:46`). Reelsberry carries the same
  line (`reelsberry@9cc7d9279:apps/reelsberry/mix.exs:37`).
- `packages/lagrange_test_kit_web/mix.exs:52-69` marks its own stack
  `only: :test` (gatehouse, lagrange_test_kit, ash_authentication_phoenix,
  assent, phoenix_test, phoenix_test_playwright). A product loads the kit
  with `env: Mix.env()` (`axonn@3c750c545:apps/axonn_web/mix.exs:64-65`,
  `axonn@3c750c545:apps/axonn_admin/mix.exs:66-67`), so a dev `mix deps.get` loads it in
  `:dev` and fetches none of them. The loop host's lane gate runs exactly
  that (`lagrange-lane-gate:667`).
- The test template compiled against the framework checkout's lock, not the
  product's: on 2026-11-21 the pin's lock had `rewrite` 1.3.0 and `phoenix`
  1.8.16 while Axonn's had 1.3.1 and 1.8.17, and the template build failed
  with "lock mismatch" (`packages/lagrange_kernel/mix.exs:100`,
  `lockfile/0` reads `../../mix.lock`). `align-the-test-template-with-the-products-lock`
  (approved, 0 of 6) plans the fix for `ash` and `boundary` only. On
  Axonn main (dafedc976) every fresh test database template build runs in
  the kernel's directory against the pin's lock and stops on that error.
- `ex_sandbox` is declared three times with `override: true`
  (`packages/lagrange_browser/mix.exs:55`,
  `packages/lagrange_hosting/mix.exs:90`,
  `packages/lagrange_model_access/mix.exs:113`). Lagrange main is at
  v1.13.0 (`./mix.lock:39`, since f75c72b71), which carries 1.12.3's
  failed-boot scope cleanup; the pin 9233b445d is at v1.12.2. Neither
  product's `mix.exs` names `ex_sandbox` (Axonn dafedc976, Reelsberry
  9cc7d9279), so a product takes the fix by moving its pin, and a product
  line added to get it early is glue `platform/FR-319` forbids keeping.

## What Changes

- **One call per package** (`platform/FR-318`). The private `lagrange/1`
  that `platform/FR-079` already allows returns a package's whole
  dependency options, `[path: <checkout>/packages/<name>, env: Mix.env()]`,
  so an app writes `{:lagrange_engine, lagrange(:lagrange_engine)}` plus
  only the options of its own (`only:`, `runtime:`). `lagrange_kernel.upgrade`
  rewrites the attribute form and the root literal pin in place, and
  `Lagrange.Product.Wiring.findings/1` names any hand-built path into the
  checkout and any hand-written `env:` on a Lagrange package.
- **A package declares what it needs** (`platform/FR-319`). No package hides
  behind `optional: true` a dependency its own compile needs in the env a
  product loads it in, and no package a product takes `only: :test` limits
  its own stack with `only: :test`. `gatehouse` declares `igniter` as a
  plain dev and test dependency; `lagrange_test_kit_web` declares its stack
  with no `only:`. A kernel test refuses a package `mix.exs` that
  breaks either rule.
- **The test template compiles from the product's lock**
  (`platform/FR-320`). A follow-up to
  `align-the-test-template-with-the-products-lock`: every dependency the
  template compiles resolves from the product's `mix.lock`, not only `ash`
  and `boundary`, and a drift between the two locks is reported, not
  refused, when the product's lock resolves.

## Non-Goals

- A Mix archive or a required `.exs` file for the helper: the private
  function of `platform/FR-079` and `platform/FR-271` is the one place, and
  the upgrader writes it.
- Moving the pin to stable tags: `move-a-products-pin-to-each-stable-tag`
  and `pin-products-to-a-stable-release-tag`.
- Reading undeclared transitive deps in `usage_rules.sync`: that task is
  upstream's. This change only drafts the issue for its authors (design
  D6, task 4.3); Axonn's `live_optimistic` line stays until a release reads
  them.
- Product-only duplication such as Axonn's two `heroicons` lines.
- `phoenix_live_dashboard` in `axonn@3c750c545:apps/axonn_web/mix.exs:57`: the app calls it
  in its own router, so the line is a real dependency, not glue.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-318` to `platform/FR-320` beside
  `platform/FR-079`, `platform/FR-105` and `platform/FR-271`.

## Impact

- `lagrange_kernel`: `Lagrange.Product.Upgrade.RootPin` and a sibling
  rewrite for app `mix.exs` files, `Lagrange.Product.Wiring`, and
  `Lagrange.Platform.Release.Template.build/3`.
- `gatehouse/mix.exs`, `lagrange_test_kit_web/mix.exs`, and a kernel test
  over every package `mix.exs`.
- `Lagrange.Platform.Starter` writes the new form (the starter's
  `lagrange/1` and dependency lines, `packages/lagrange_kernel/lib/lagrange/platform_starter.ex:52-81`).
- Every product's `mix.lock` gains the test kit's stack on a dev fetch.

## Consumers

- Axonn, through `axonn@3c750c545:apps/axonn/mix.exs` (19 Lagrange package lines) and the
  root pin at `axonn@3c750c545:mix.exs:61-66`.
  Cost: one `mix lagrange_kernel.upgrade` run and a lock refresh.
  Escape hatch: an app keeps a literal `path:` line; Wiring reports it and
  nothing refuses it.
- Reelsberry, through `reelsberry@9cc7d9279:apps/reelsberry/mix.exs:39-53`.
  Cost: the same.
  Escape hatch: the same.

## Assumptions

- `Mix.env()` inside `lagrange/1` is the env of the `mix.exs` being
  evaluated, which is what every hand-written `env: Mix.env()` passes today.
- Dropping `only: :test` inside `lagrange_test_kit_web` adds no dependency
  to a product's release, because the product takes the kit `only: :test`.
