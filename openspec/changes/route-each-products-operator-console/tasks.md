## 1. Route

- [ ] 1.1 Write `deployment/FR-1940/S1` to `S5` in `packages/lagrange_host/test/host_edge_test.exs`, then derive `admin_host` in `LagrangeHost.Allocation`, declare and check it in `LagrangeHost.Edge.check/2`, render `admin-route.caddy.j2` from `tenant-site.caddy.j2` and `sandboxes.caddy.j2`, and set `lagrange_admin_host` in the platform defaults. Verify line: `deployment/FR-1940/S1` to `S5` pass in `packages/lagrange_host/test/host_edge_test.exs`, and `deployment/FR-228/S1`, `deployment/FR-229/S1` and `deployment/FR-236/S1` pass beside them. {after: none} {tokens: 80000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/allocation.ex -- admin_host/1 returns the tenant unchanged for a row with domains
  Caught-by: packages/lagrange_host/test/host_edge_test.exs -- a row without admin_host routes admin. and its first domain to both slots' console ports

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate route-each-products-operator-console --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.1} {tokens: 10000}
