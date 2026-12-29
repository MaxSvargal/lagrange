## 1. A tenant's instance

- [x] 1.1 Write `deployment/FR-2304/S1` to `S3` first in `packages/lagrange_host/test/tenant_instance_test.exs` over a fixture tenant (release `shop`, `lagrange_host: owner`, `lagrange_instances: [shopstage]`), driving `mix host.converge --dry-run` and `mix host.deploy --dry-run` with and without `--instance`; red on the refused switch. Then resolve a tenant's instances from `lagrange_instances` in `LagrangeHost.instance!/3` and pass the instance's extra vars in `host.converge`, by design D1 and D2. Verify S1 to S3 and `test/host_instance_test.exs`. Oracle: S2 compares with the inventory without `lagrange_instances`. Fault-injection plan: keep production's `lagrange_products` in the instance converge; S1 fails on the missing products var. {tokens: 30000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host.ex -- `instance!/3` read only `lagrange_tenants` rows for a tenant
  Caught-by: packages/lagrange_host/test/tenant_instance_test.exs -- "the converge names the instance as the only product and leaves the port to the ledger"
- [x] 1.2 Write `deployment/FR-2304/S4` first in `packages/lagrange_host/test/tenant_instance_ledger_test.exs`, running the tenant play's ledger pre-tasks through `LagrangeHost.LocalPlay` over a scratch ledger; red while a row of another release passes. Then add the release assert to `platform/tasks/host_ledger.yml`, by design D3. Verify S4. Oracle: the refusal names `shopstage` and release `shop`. Fault-injection plan: drop the assert; the other-release case passes and the test fails. {tokens: 20000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/tasks/host_ledger.yml -- the release assert was absent
  Caught-by: packages/lagrange_host/test/tenant_instance_ledger_test.exs -- "a row of another release, or of none, stops the converge naming both"

## 2. Ports of the instance's row

- [x] 2.1 Write `deployment/FR-2238/S1` first in `packages/lagrange_host/test/tenant_instance_ledger_test.exs`, resolving the `host_context` and `platform` defaults through a local play; red while a host repo's instance gets 4000, 4100 and 4369. Then add `lagrange_instance_row` and `lagrange_instance_release` and take the slot table and epmd port from the row, by design D4. Verify S1 and S4. Oracle: `demo` keeps the default ports. Fault-injection plan: drop the `lagrange_instance_row` branch; the host repo case fails. {tokens: 15000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/defaults/main.yml -- `lagrange_slot_table` and `lagrange_epmd_port` looked the instance up in `lagrange_host_products`
  Caught-by: packages/lagrange_host/test/tenant_instance_ledger_test.exs -- "a host repo's instance takes its allocated row's ports, and production keeps its own"
- [x] 2.2 Write `deployment/FR-2238/S2` first in `packages/lagrange_host/test/release_env_test.exs`; red while `kernel.env.j2` reads the default table. Then read `lagrange_slot_table` with the default as fallback, by design D4. Verify S2. Oracle: `PORT`, `ADMIN_PORT` and the upstream. Fault-injection plan: restore the default table in the template; S2 fails on 4000. {tokens: 10000}
  Fault-injection: packages/lagrange_host/priv/ansible/release_env/kernel.env.j2 -- `PORT`, `ADMIN_PORT` and `LAGRANGE_PLATFORM_UPSTREAM` read `lagrange_default_slot_table`
  Caught-by: packages/lagrange_host/test/release_env_test.exs -- "an instance's kernel lines name its own slots' ports"

## 3. Reelsberry and Axonn

- [x] 3.1 {host: axonn-prod} In Axonn add the `reelsberrystage` row (index 3, `release: reelsberry`, domains `stage.reelsberry.com`, extensions `lagrange_storage`) to `lagrange_tenants` and converge the host. In Reelsberry set `lagrange_instances: [reelsberrystage]` and `{{ lagrange_product }}` for its per-instance literals, then `mix host.converge --instance reelsberrystage` and `mix host.deploy --instance reelsberrystage`. Verify: `https://stage.reelsberry.com` answers 200 and `https://reelsberry.com` kept its unit start time. {no-behavior: a recorded run on a real host; graded by 1.1, 1.2 and 2.1} {tokens: 15000} {tier: standard} {no-behavior: moved to adopt-finished-platform-changes-in-the-products}

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate run-a-staging-instance-of-a-tenant-product --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 5000}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
