## 1. A snapshot with no sandbox (target: Axonn's environment stores captured and restored without a sandbox ref)

- [ ] 1.1 Write `sandbox/FR-1556/S1` to `S3` first in `packages/lagrange_hosting/test/lagrange/hosting/store_snapshots_without_a_sandbox_test.exs`, provisioning a store with no sandbox as the existing snapshot tests do; all three are red on the base. Then make `StoreSnapshot.sandbox_ref` nullable with its migration (`mix ash.codegen`), make `:sandbox_ref` optional in `capture/1`'s subject, and add design D2's refusal to `restore/2`. Verify S1 to S3 and the existing `store_snapshots` tests. Oracle: a restore that captures `:pre_restore` before the refusal fails S3. {tokens: 40000}

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate take-a-store-snapshot-without-a-sandbox --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
