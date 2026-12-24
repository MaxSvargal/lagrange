## 1. The files artifact

- [ ] 1.1 Write `sandbox/FR-1568/S1` to `S3` first in `packages/lagrange_hosting/test/lagrange/hosting/static_artifact_test.exs`, asserting through the provisioner port that no sandbox is started; red today. Then add `kind` to `packages/lagrange_hosting/lib/lagrange/hosting/artifact.ex` with a migration in `packages/lagrange_hosting/priv/repo/migrations/`, store a `:files` artifact under the data directory, and choose the phase list by kind in `packages/lagrange_hosting/lib/lagrange/hosting/workers/deployment_worker.ex` (design D1, D2). Verify the file passes. {tokens: 40000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/workers/deployment_worker.ex -- a `:files` deploy walks the release phases: S1 fails with a provision call recorded
  Oracle: a promotion that re-stores the files passes S2's page check and fails its same-artifact assertion.

## 2. The edge route

- [ ] 2.1 Write `routing/FR-063/S1` to `S4` first in `packages/lagrange_hosting/test/lagrange/hosting/routing/static_route_test.exs`, reading the Caddy JSON the reconciler writes and, for S2, swapping roots under 50 concurrent reads of a temporary directory; red today. Then write the static route kind, the symlink swap and the cache headers in `packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_reconciler.ex` (design D2 to D4). Verify the file and `caddy_reconciler_test.exs` pass. {after: 1.1} {tokens: 40000} {tier: standard}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_reconciler.ex -- the root names the artifact instead of the environment: S2 fails because a deploy rewrites the route mid-read; every path gets the immutable header: S4 fails on `index.html`
  Oracle: a swap that deletes the old root before linking the new passes S1 and fails S2 with a 404 during the swap.

## 3. Docs and gates

- [ ] 3.1 Name `kind: :files` and the cache rules in `packages/lagrange_hosting/usage-rules.md`. Verify `openspec validate serve-a-static-environment-from-its-files --strict` exits 0. {no-behavior: documentation} {tokens: 5000} {tier: standard}
- [ ] 3.2 Run the lane gate and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tokens: 5000} {tier: standard}
