## 1. Phoenix names

- [ ] 1.1 Write `sandbox/FR-1574/S1` and `S2` first in `packages/lagrange_hosting/test/lagrange/hosting/standard_names_test.exs`, with fixture workspaces whose `config/runtime.exs` reads the standard names or the old ones; red today. Then write the names in `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex` (design D1, D4), the old ones only by `reads_old_names?/1` (design D2), and read `SECRET_KEY_BASE` first in `packages/lagrange_hosting/lib/lagrange/hosting/materialized_app.ex`. Verify the file and `credentials_test.exs` pass. {tokens: 35000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex -- the secret is not URL-encoded in `DATABASE_URL`: S1 fails with a secret holding `@`
  Oracle: old names written always pass S2 and fail S1's absence assertion.

## 2. S3 names

- [ ] 2.1 Write `sandbox/FR-1575/S1` and `S2` first in the same file; red today. Then deliver the S3 names from the project's object store credentials in `packages/lagrange_hosting/lib/lagrange/hosting/application_env.ex`. Verify the file passes. {after: 1.1} {tokens: 20000} {tier: standard}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/application_env.ex -- `S3_BUCKET` is the platform's bucket name: S1 fails with another project's prefix reachable

## 3. OpenAI names

- [ ] 3.1 Write `sandbox/FR-1576/S1` and `S2` first in the same file; red today. Then make `Lagrange.Hosting.AiToken.deliverables/1` in `packages/lagrange_hosting/lib/lagrange/hosting/ai_token.ex` emit `OPENAI_BASE_URL` (the gateway URL plus `/v1`, design D3) and `OPENAI_API_KEY`, and the old AI names only for an application that reads them. Verify the file and `ai_token_test.exs` pass. {after: 1.1} {tokens: 20000} {tier: standard}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/ai_token.ex -- the base URL without `/v1`: S1 fails on its value

## 4. Docs and gates

- [ ] 4.1 List the names in `packages/lagrange_hosting/usage-rules.md` and `packages/lagrange_hosting/README.md`. Verify `openspec validate deliver-tenant-apps-the-standard-variable-names --strict` exits 0. {no-behavior: documentation} {tokens: 5000}
- [ ] 4.2 Run the lane gate and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tokens: 5000} {tier: standard}
