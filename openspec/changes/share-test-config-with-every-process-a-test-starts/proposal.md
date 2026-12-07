## Why

A product test that changes a payment provider, or configures a process its application started, cannot use the test kit's `with_config/2`. It writes the node's application environment and restores it by hand. Another suite running at the same moment then reads that value.

- **Payments ignore a test's config.** `lagrange_payments` reads `Application.get_env/3` directly at eleven sites. Its one `LagrangePayments.Config` reader picks the test kit only when the package itself is compiled for `:test`. Billing and hosting depend on it without `env: Mix.env()` (`packages/lagrange_billing/mix.exs:58`, `packages/lagrange_hosting/mix.exs:79`), and so does Axonn (`axonn@3c750c545:apps/axonn/mix.exs:98`), unlike every other Lagrange dependency (`axonn@3c750c545:apps/axonn/mix.exs:71-81`). The package is therefore compiled for `:prod` in a product's test build. Both products write `:lagrange_payments` node-wide instead:
  - Axonn in `axonn@3c750c545:apps/axonn/test/promoted/take_payments_through_ameriabank/support/ameriabank_env.ex:10-21`, recorded as a `put_env` seam (`axonn@3c750c545:ops/seams.exs:117-120`);
  - Reelsberry in `reelsberry@9cc7d9279:apps/reelsberry_web/test/support/pipeline_fixtures.ex:167-168` and `reelsberry@9cc7d9279:apps/reelsberry/test/reelsberry/catalog/plans_test.exs:71-73`.
- **A running process cannot be lent a test's config.** `with_config/2` reaches the test's own tree, and in an `async: false` test also the application's processes. An `async: true` test has no way to name one running process, such as a reconciler, a registry child or a design lane, and say "this one reads my values", the way `Ecto.Adapters.SQL.Sandbox.allow/3` lends a connection. So Axonn writes node-global env in four more helpers:
  - `axonn@3c750c545:apps/axonn/test/support/fake_caddy_admin.ex:65-88`;
  - `axonn@3c750c545:apps/axonn/test/support/role_prompts.ex:212-221`;
  - `axonn@3c750c545:apps/axonn/test/support/variant_sweep_world.ex:43-55`;
  - `axonn@3c750c545:apps/axonn/test/support/scripted_cli.ex:128-158`.

## What Changes

- **Payments read a test's config in a product's test build** (`testing/FR-1464`).
  - Every `lagrange_payments` read goes through `LagrangePayments.Config.get_env/2`.
  - Billing and hosting declare `lagrange_payments` with `env: Mix.env()`, and a guard holds every in-repo Lagrange runtime dependency to it.
  - `mix lagrange_kernel.upgrade` adds `env: Mix.env()` to a product's Lagrange runtime dependency that lacks it.
- **A test lends itself to a running process** (`testing/FR-1465`). `LagrangeTestKit.Owner.allow(pid_or_name, owner \\ self())` registers a running process under the test, as `Ecto.Adapters.SQL.Sandbox.allow/3` does for a connection.
  - Until the test exits, `LagrangeTestKit.Owner.lookup/0` in that process, and in the processes it starts, returns the test. So the process reads the test's `with_config/2` values and its other overlays.
  - It also allows the process on each repo where the test holds a sandbox connection, so one call lends both the config and the database (design D5).
  - At the test's exit the process is released, not stopped.
  - A process another live test holds is lent once that test exits; after a timeout `allow/2` raises, naming the holding test.
- **Adoption.**
  - Axonn deletes `ameriabank_env.ex`, `ScriptedCli.node_global!/0` and the four put-and-restore pairs. It replaces them with `with_config/2` and `allow/2`, drops each `Ecto.Adapters.SQL.Sandbox.allow/3` call that `allow/2` now covers, drops the `put_env` seam row, and turns the touched modules `async: true` where nothing else holds them serial.
  - Reelsberry replaces its two YooKassa put-and-delete pairs with `with_config/2`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-kit`: payments honour a test's config, and a test lends its config to a running process.

## Impact

- **`lagrange_payments`:** the eleven `Application.get_env` reads move behind `LagrangePayments.Config`.
- **`lagrange_billing`, `lagrange_hosting`:** their `lagrange_payments` dependency gains `env: Mix.env()`.
- **`lagrange_kernel`:**
  - an upgrade step adds `env: Mix.env()` to a product's Lagrange runtime dependency that lacks it;
  - a guard test fails on an in-repo Lagrange runtime dependency declared without it.
- **`lagrange_test_kit`:** `LagrangeTestKit.Owner.allow/2`; `lookup/0` and the neighbour walk read a lent process's row, and `close/1` releases it.
- **`lagrange_gen`:** the `put_env` hint of `mix lagrange_gen.check_tests` names `Owner.allow/2` for a running process.
- **Axonn**, once it takes the pin: the five helpers above, `ops/seams.exs` and the test modules that use them.
- **Reelsberry**, once it takes the pin: `pipeline_fixtures.ex` and `plans_test.exs`. It reaches payments through billing, so its `mix.exs` does not change.

## Non-Goals

- **Production reads.** In a build without the test kit, `LagrangePayments.Config` stays `Application.get_env/3`.
- **`:persistent_term` and ETS state.** `LagrangeTestKit.State` holds those, unchanged.
- **Gatehouse's own seams.** `run-the-sync-test-modules-async-and-split-the-long-poles` scopes those with `Gatehouse.Config.lend/1`.
- **Making payments depend on `lagrange_resource`.** The package stays installable without the kernel, so it keeps its own reader.

## Evidence

- **Lagrange**
  - `lagrange@680b745292:packages/lagrange_payments/lib/lagrange_payments/config.ex:10-19` switches on the package's own `Mix.env()`.
  - The direct reads are at:
    - `lagrange@680b745292:packages/lagrange_payments/lib/lagrange_payments/provider.ex:134`;
    - `lagrange@680b745292:packages/lagrange_payments/lib/lagrange_payments/providers/fake.ex:33`;
    - `lagrange@680b745292:packages/lagrange_payments/lib/lagrange_payments/providers/stripe.ex:64`;
    - `lagrange@680b745292:packages/lagrange_payments/lib/lagrange_payments/providers/yookassa.ex:272`, `:320` and `:325`;
    - `lagrange@680b745292:packages/lagrange_payments/lib/lagrange_payments/stripe.ex:55`;
    - `lagrange@680b745292:packages/lagrange_payments/lib/lagrange_payments/fake.ex:317`;
    - `lagrange@680b745292:packages/lagrange_payments/lib/lagrange_payments/remote_ip.ex:72`;
    - `lagrange@680b745292:packages/lagrange_payments/lib/lagrange_payments/clock.ex:20`.
  - `packages/lagrange_test_kit/lib/lagrange_test_kit/config.ex:19-24` sets a value for the calling process and its tree, and shares it only from an `async: false` test.
  - `packages/lagrange_test_kit/lib/lagrange_test_kit/owner.ex:22-28` resolves the test from the process's own dictionary and neighbours, so a process the test did not start cannot be pointed at it.
  - `packages/lagrange_kernel/lib/lagrange/platform_starter.ex:53` already writes `env: Mix.env()` for each runtime package of a new product.
- **Axonn:** see Why.

## Consumers

- `apps/axonn/test/promoted/take_payments_through_ameriabank/support/ameriabank_env.ex` in Axonn writes payment provider config node-wide, and four Axonn helpers write other packages' config node-wide.
  Cost: one reader moved onto eleven call sites, three dependency options, one upgrade step, one test kit function.
  Escape hatch: an `async: false` test can still write the node's env through `LagrangeTestKit.State.hold_global_config/0`, which undoes it.
- `apps/reelsberry_web/test/support/pipeline_fixtures.ex` in Reelsberry points YooKassa at a `Req.Test` stub node-wide, and so does `plans_test.exs`; both become `with_config/2`.
