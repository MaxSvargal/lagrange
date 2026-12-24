## 1. Connection variables

- [ ] 1.1 Write `sandbox/FR-1572/S1` and `S2` first in `packages/lagrange_hosting/test/lagrange/hosting/connection_env_test.exs` with a fixture provider declaring `env/1`; red today. Then add the optional `env/1` callback to `packages/lagrange_kernel/lib/lagrange/integrations/provider.ex` and write connection variables in `packages/lagrange_hosting/lib/lagrange/hosting/application_env.ex` in the order of design D2. Verify the file and `application_env_test.exs` pass. {tokens: 30000} {tier: standard}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/application_env.ex -- connection variables after typed secrets: S2 fails with the connection's value winning
  Oracle: variables taken from every connection, not the default per direction, pass S1 and fail when a second paused connection exists.

## 2. Test mode only in sandboxes

- [ ] 2.1 Write `sandbox/FR-1573/S1` to `S3` first in the same file; red today. Then add `test_credentials` to `packages/lagrange_kernel/lib/lagrange/integrations/connection.ex` with its migration, the optional `live?/1` and `test_mode?/0`, the choice by environment kind and the fake provider fallback (design D3, D4), and declare the callbacks in `packages/lagrange_payments/lib/lagrange_payments/providers/`. Verify the file passes. {after: 1.1} {tokens: 40000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/application_env.ex -- the `live?/1` check runs only on connection values: S3 fails with a typed live key reaching the sandbox
  Oracle: a choice by environment name instead of kind passes S1 and fails S2 for a staging environment named `sandbox-demo`.

## 3. Docs and gates

- [ ] 3.1 Name `env/1`, `live?/1`, `test_mode?/0` and `test_credentials` in `packages/lagrange_kernel/usage-rules.md` and `packages/lagrange_hosting/usage-rules.md`. Verify `openspec validate deliver-a-connections-secrets-to-an-environment --strict` exits 0. {no-behavior: documentation} {tokens: 5000} {tier: standard}
- [ ] 3.2 Run the lane gate and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tokens: 5000} {tier: standard}
