## 1. Contributed children

- [x] 1.1 Write `platform/FR-322/S1` and `S2` in `packages/lagrange_kernel/test/lagrange/product/wiring_test.exs` over a fixture product whose web application starts `LagrangeWeb.IdentityAnnouncement`. Extend `Lagrange.Product.Shape.children/1` to compare each child with the installed `default:` and `always:` extensions' `children([])` and to ignore a departure for a contributed child (design D2, D3). Verify both scenarios and the rest of `wiring_test.exs`. Oracle: S1 fails when the departure still silences the child. {tokens: 40000}
  written, not run (no-check mode); findings/2 takes contributed: since kernel tests do not load the web kit

## 2. Operator command

- [x] 2.1 Write `platform/FR-323/S1` in `packages/lagrange_kernel/test/lagrange/operator_commands_test.exs` and add the `operators.backfill_studio_accounts` row to `Lagrange.Platform.Kernel.operator_commands/0`. Verify the scenario. Oracle: the test fails with `unknown command` without the row. {tokens: 10000}
  written, not run (no-check mode); the row was already on main, so only the scenario test was added; the file moves to DataCase for the database

## 3. Gates

- [ ] 3.1 `mix precommit`, the `lagrange_kernel` suite and `mix openspec.check` are green. {no-behavior: gate runs} {tokens: 15000} {tier: standard}

## 4. Products (after the pin, and with `let-extensions-contribute-routes-and-setup` task 7.1)

- [ ] 4.1 Axonn: run `mix lagrange_kernel.upgrade` and read the contributed-child findings. In one commit, do three things. First, list `LagrangeWeb.Extension` and `LagrangeAdminWeb.Extension` in `apps/axonn/lib/axonn/product.ex`. Second, delete the children, the `load_calculations()` call, the internal endpoint's `guarded/2` call and the departures the findings name (proposal, Impact). Third, delete the four operator mix tasks and point `docs/` at `mix lagrange.op`. Verify the Axonn suites the touched files map to, a dev boot that serves `/api/v1/open_api`, and `mix lagrange.op operators.backfill_studio_accounts`. Oracle: the upgrade prints no contributed-child finding. {tokens: 60000}
- [ ] 4.2 Reelsberry: run `mix lagrange_kernel.upgrade`. In one commit, list `LagrangeWeb.Extension` in `apps/reelsberry/lib/reelsberry/product.ex` and delete the throttle counter and identity announcement from `apps/reelsberry_web/lib/reelsberry_web/application.ex`. Reelsberry serves `/api/v1` behind bearer tokens (design D7). Verify the `reelsberry_web` suite, a dev boot that signs in, and `/api/v1/open_api` on that boot. Oracle: the upgrade prints no contributed-child finding. {tokens: 25000}
