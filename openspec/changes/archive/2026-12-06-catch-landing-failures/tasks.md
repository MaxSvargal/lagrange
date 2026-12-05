## 1. Hosting

- [x] 1.1 Tag the existing test in `packages/lagrange_hosting/test/lagrange/hosting/beam/refit_test.exs` "a waiting start fits by what it would reserve, not by its cap" with `@tag scenario: "sandbox/FR-320/S1"`, and cite `sandbox/FR-320` where `Placements.room_for?/1` takes a record; oracle: the test passes and fails when `room_for?/1` uses `memory_limit_mb`
- [x] 1.2 Add a capacity reading to `Lagrange.Hosting.Beam.Placements` (gateways' total, reserved and status; waiting starts and the oldest wait); oracle: a unit test over two gateways and one waiting start

## 2. Host status

- [x] 2.1 Add a `capacity` subcommand to `product-sandbox-launch` in `packages/lagrange_host` that prints the reading through the release's `rpc`, and a `sandbox-capacity` item in `lagrange-status`; oracle: `test/sandbox_capacity_status_test.exs` scenarios `deployment/FR-429/S1` to S3 against a fixture tool
- [x] 2.2 Report the item in `mix host.status` and `mix host.probe` with `mix host.logs` as the next step of a failure in `LagrangeHost.Report`; oracle: S1's `mix host.status` assertion

## 3. Framework pin

- [x] 3.1 Warn in `mix lagrange.upgrade` (`packages/lagrange_gen`) when the ref is not reachable from the framework's `origin/main`; oracle: `test/lagrange_gen/framework_pin_test.exs` `platform/FR-277/S1` over a temporary git repository
- [x] 3.2 Add the `framework_pin` gate step for products in `packages/lagrange_gen`, reading the pin from `mix.lock`; oracle: `platform/FR-277/S2` and S3
- [x] 3.3 Add the step to the product template's `.gatehouse.exs` `prepush`; oracle: a generated product's `mix gatehouse.brief --gates` lists it

## 4. Shared passes

- [x] 4.1 Read sibling worktrees' `_build/<gate>.passed` in `mix gatehouse.passed` (`packages/gatehouse`), reusing the tree check of `Gatehouse.PassImport`; oracle: `test/gatehouse/passed_worktrees_test.exs` `testing/FR-1411/S1` and S2 over two worktrees of a temporary repository

## 5. Preflight repairs

- [x] 5.1 Detect apps with an `assets.build` alias and missing or stale `priv/static/assets` in `Gatehouse.Preflight`, run `npm ci` then `mix assets.build` for them, and report a gap only on failure; oracle: `test/gatehouse/gate_preflight_test.exs` `testing/FR-1412/S1` to S3 over a temporary project

## 6. Gates

- [x] 6.1 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0
  Fault-injection: openspec/changes/catch-landing-failures/tasks.md -- none, a gate-run task changes no behavior
  Caught-by: openspec/changes/catch-landing-failures/tasks.md -- not applicable, the gates it names are the check
