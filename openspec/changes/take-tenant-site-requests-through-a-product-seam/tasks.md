## 1. The seam

- [ ] 1.1 Write `routing/FR-064/S1` to `S4` first in `packages/lagrange_hosting/test/lagrange/hosting/site/site_seam_test.exs` with a fixture handler and `Plug.Test`; red today. Then add `packages/lagrange_hosting/lib/lagrange/hosting/site.ex` (Host lookup, origin and fetch-metadata check, rate limit, idempotency per design D3 with its migration), `packages/lagrange_hosting/lib/lagrange/hosting/site_handler.ex`, and the `/_site/` route in `packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_reconciler.ex`. Verify the file passes. {tokens: 45000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/site.ex -- the origin check runs on GET only: S2 fails with a cross-site POST reaching the handler
  Oracle: idempotency keyed by key alone passes S3 and fails S4, where two tenants send the same key.

## 2. Limits

- [ ] 2.1 Write `routing/FR-065/S1` to `S3` first in `packages/lagrange_hosting/test/lagrange/hosting/site/site_limits_test.exs`, with handlers that allocate, sleep on a message, or block; red today. Then add `packages/lagrange_hosting/lib/lagrange/hosting/site/limiter.ex` and run each request as design D2 says. Verify the file passes. {after: 1.1} {tokens: 35000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/site/limiter.ex -- the counter is global, not per tenant: S2 fails with tenant B refused while only A is busy
  Oracle: a limiter that refuses the ninth at once passes S2's count and fails its 1 s wait.

## 3. Handles, suite, version

- [ ] 3.1 Write `routing/FR-066/S1` to `S3` first in `packages/lagrange_hosting/test/lagrange/hosting/site/site_handles_test.exs` over two environment stores; red today. Then add `packages/lagrange_hosting/lib/lagrange/hosting/site/handles.ex`, `packages/lagrange_hosting/lib/lagrange/hosting/site_handler/suite.ex` (outside any `Mix.env() == :test` wrapper) and the version check (design D4, D5). Verify the file passes and the suite passes over the fixture handler. {after: 1.1} {tokens: 40000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/site/handles.ex -- `presign/2` takes the prefix from its argument: S1 fails with tenant B's object presigned

## 4. Docs and gates

- [ ] 4.1 Name the seam, the limits and the suite in `packages/lagrange_hosting/usage-rules.md`. Verify `openspec validate take-tenant-site-requests-through-a-product-seam --strict` exits 0. {no-behavior: documentation} {tokens: 5000}
- [ ] 4.2 Run the lane gate and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tokens: 5000} {tier: standard}
