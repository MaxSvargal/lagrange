## 1. Authorization

- [x] 1.1 Make `Lagrange.ModelAccess.Credential`'s update actions authorize against the stored row: an update policy over `Lagrange.ModelAccess.Credential.StoredInTenant`, a check that reads the persisted `tenant_ref` and compares it with the scope's tenant, so a missing row and another tenant's row are both refused `:forbidden` (`verification/FR-013`). A row with no id answers `:maybe`, so the kit's probe does not take the action for refused. Remove the three `domain_skip:` entries of `packages/lagrange_model_access/config/test.exs`; the mounted `revoke`, `rotate` and `expire` `missing_row` examples run and pass. {tokens: 40000}
  Verify: `cd packages/lagrange_model_access && mix test` green with the mount on (814 tests, the three `missing_row` examples among them).
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/credential.ex -- the update policy replaced by `authorize_if(always())`; the `revoke`, `rotate` and `expire` `missing_row` examples went red.
  Caught-by: packages/lagrange_model_access/test/derived.lock -- the mounted domain suite's `Lagrange.ModelAccess.Credential.revoke`, `rotate` and `expire` `missing_row` examples (`LagrangeTestKit.Mounted.Lagrange.Examples.Domain` over `Lagrange.ModelAccess`).

- [x] 1.2 Delete `packages/lagrange_model_access/test/lagrange/model_access/credential_skip_test.exs`, which asserted the three skips. The `domain_skip:` feature keeps its own kit test, `packages/lagrange_resource/test/lagrange/examples/domain_skip_keys_test.exs`. {no-behavior: removes a test of a skip that no longer exists}
  Verify: `cd packages/lagrange_model_access && mix test` green.

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate check-the-stored-credential-row-on-update --strict`. {no-behavior: gate runs}
  Verify: each passes.
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
