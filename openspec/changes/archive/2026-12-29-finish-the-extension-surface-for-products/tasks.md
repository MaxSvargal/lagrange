## 1. Contributed children

- [x] 1.1 Write `platform/FR-322/S1` and `S2` in `packages/lagrange_kernel/test/lagrange/product/wiring_test.exs` over a fixture product whose web application starts `LagrangeWeb.IdentityAnnouncement`. Extend `Lagrange.Product.Shape.children/1` to compare each child with the installed `default:` and `always:` extensions' `children([])` and to ignore a departure for a contributed child (design D2, D3). Verify both scenarios and the rest of `wiring_test.exs`. Oracle: S1 fails when the departure still silences the child. {tokens: 40000}
  Verify: `wiring_test.exs` run on 2026-12-29, 36 passed; findings/2 takes contributed: since kernel tests do not load the web kit
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/shape.ex:188 -- a contributed child keyed by its own name, so the departure still silences it
  Caught-by: packages/lagrange_kernel/test/lagrange/product/wiring_test.exs -- platform/FR-322/S1 "a kit child started by hand is reported with its extension", 35 of 36 passed

## 2. Operator command

- [x] 2.1 Write `platform/FR-323/S1` in `packages/lagrange_kernel/test/lagrange/operator_commands_test.exs` and add the `operators.backfill_studio_accounts` row to `Lagrange.Platform.Kernel.operator_commands/0`. Verify the scenario. Oracle: the test fails with `unknown command` without the row. {tokens: 10000}
  Verify: `operator_commands_test.exs` and `operator_commands_backfill_test.exs` run on 2026-12-29, 9 passed; the row was already on main, so only the scenario test was added; the file moves to DataCase for the database
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_kernel.ex:54 -- removed the `operators.backfill_studio_accounts` row
  Caught-by: packages/lagrange_kernel/test/lagrange/operator_commands_test.exs -- platform/FR-323/S1 "operators.backfill_studio_accounts gives an operator without one its account"; `operator_commands_backfill_test.exs` failed too, 7 of 9 passed

## 3. Gates

- [x] 3.1 `mix precommit`, the `lagrange_kernel` suite and `mix openspec.check` are green. {no-behavior: gate runs} {tokens: 15000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
  Moved: the suites, the `affected` step and the prepush of this task run once for all, in task 49.1 of `verify-finished-changes-on-their-hosts`.

## 4. Products (after the pin, and with `let-extensions-contribute-routes-and-setup` task 7.1)

- [x] 4.1 Axonn: run `mix lagrange_kernel.upgrade` and read the contributed-child findings. In one commit, do three things. First, list `LagrangeWeb.Extension` and `LagrangeAdminWeb.Extension` in `apps/axonn/lib/axonn/product.ex`. Second, delete the children, the `load_calculations()` call, the internal endpoint's `guarded/2` call and the departures the findings name (proposal, Impact). Third, delete the four operator mix tasks and point `docs/` at `mix lagrange.op`. Verify the Axonn suites the touched files map to, a dev boot that serves `/api/v1/open_api`, and `mix lagrange.op operators.backfill_studio_accounts`. Oracle: the upgrade prints no contributed-child finding. {tokens: 60000} {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
- [x] 4.2 Reelsberry: run `mix lagrange_kernel.upgrade`. In one commit, list `LagrangeWeb.Extension` in `apps/reelsberry/lib/reelsberry/product.ex` and delete the throttle counter and identity announcement from `apps/reelsberry_web/lib/reelsberry_web/application.ex`. Reelsberry serves `/api/v1` behind bearer tokens (design D7). Verify the `reelsberry_web` suite, a dev boot that signs in, and `/api/v1/open_api` on that boot. Oracle: the upgrade prints no contributed-child finding. {tokens: 25000} {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
