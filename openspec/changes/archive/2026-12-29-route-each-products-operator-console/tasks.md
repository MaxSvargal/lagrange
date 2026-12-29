## 1. Route

- [x] 1.1 Write `deployment/FR-1940/S1` to `S5` in `packages/lagrange_host/test/host_edge_test.exs`, then default `routes` in `LagrangeHost.Allocation`, declare and check them in `LagrangeHost.Edge.check/2`, render `route.caddy.j2` from `tenant-site.caddy.j2` and `sandboxes.caddy.j2`, and write each route's port and host from `slot.env.j2` through `lagrange_routes` in the platform defaults. Verify line: `deployment/FR-1940/S1` to `S5` pass in `packages/lagrange_host/test/host_edge_test.exs`, and `deployment/FR-228/S1`, `deployment/FR-229/S1` and `deployment/FR-236/S1` pass beside them. {after: none} {tokens: 80000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/allocation.ex -- routes/1 returns the tenant unchanged for a row with domains
  Caught-by: packages/lagrange_host/test/host_edge_test.exs -- a row naming no routes serves web on its domains and admin on admin. and its first

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate route-each-products-operator-console --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.1} {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
