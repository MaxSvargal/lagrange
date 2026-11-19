## 1. The type and the section

- [x] 1.1 Write `platform/FR-279/S1` and `S2` first in `packages/lagrange_resource/test/lagrange/resource/secrets_test.exs` over a fixture resource; red while no type exists. Then add `Lagrange.Resource.Secrets.Encrypted` with the D2 format and AAD, `warm/0` and redacted `Inspect`. Verify both scenarios. Oracle: a fixed IV makes the two S1 columns equal and fails S1; a decrypt that returns `nil` on a tag mismatch fails S2's error check. {tokens: 35000}
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/resource/secrets_test.exs` (3 tests, S1 and S2 green).
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/secrets/encrypted.ex -- a fixed all-zero IV in `seal/2`
  Caught-by: packages/lagrange_resource/test/lagrange/resource/secrets_test.exs:111 -- "the row holds no plaintext, and equal values hold different columns"
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/secrets/encrypted.ex -- a tag mismatch opened as `{:ok, nil}`
  Caught-by: packages/lagrange_resource/test/lagrange/resource/secrets_test.exs:133 -- "a flipped byte is refused with an error naming the resource and api_key" (and :146)
- [x] 1.2 Write `platform/FR-283/S1` and `S2` and `platform/FR-281/S1` first in the same file; then add the `secrets` section and its transformer (type, flags, compile errors; D1). Verify the three scenarios. Oracle: a transformer that sets the flags but keeps the plain type lets the owner's select return the value and fails `FR-281/S1`. {tokens: 40000}
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/resource/secrets_test.exs` (7 tests).
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/secrets/transformers/seal.ex -- the transformer set the flags but kept the attribute's plain type and constraints
  Caught-by: packages/lagrange_resource/test/lagrange/resource/secrets_test.exs:161 -- "a read that selects the secret, by an owner, returns no value" (and the FR-283/S1, FR-279/S1 and S2 tests)
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/secrets/transformers/seal.ex -- a secret naming no attribute was skipped instead of failing the compile
  Caught-by: packages/lagrange_resource/test/lagrange/resource/secrets_test.exs:225 -- "an unknown attribute fails the compile, naming the resource and the attribute"
- [ ] 1.3 Write `platform/FR-281/S2` first; then add `reveal/2`, `reveal!/2`, `declared/1`, the error struct and the telemetry event (D3). Verify S2 with a telemetry and log capture. Oracle: putting the value in the telemetry metadata or in the error message fails S2's "no event, log line or metadata holds" check. {tokens: 25000}

## 2. The key and rotation

- [ ] 2.1 Write `platform/FR-280/S1` and `S2` first in `packages/lagrange_kernel/test/lagrange/platform_kernel_secret_key_test.exs`; then add the config row and the `secret_key` boot check to `Lagrange.PlatformKernel`, and the suite key to the kernel's test config (D4). Verify both scenarios and the existing `platform_kernel` tests. Oracle: a check that only tests presence passes the 16-byte key and fails S2. {tokens: 20000}
- [ ] 2.2 Write `platform/FR-282/S1` and `S2` first in `packages/lagrange_resource/test/lagrange/resource/secrets_reencrypt_test.exs`; then lift the algorithm of `Lagrange.Hosting.ReencryptCredentials` into `Lagrange.Resource.Secrets.Reencrypt` and the `mix lagrange.secrets.reencrypt` task (D5). Verify both scenarios. Oracle: a rewrite that writes a value it could not decrypt changes the K3 row and fails S2; a rewrite that re-encrypts values already under K2 reports non-zero on the second run and fails S1. {tokens: 35000}

## 3. Webhook secrets

- [ ] 3.1 Write `webhooks/FR-007/S1` and `S2` first in `packages/lagrange_kernel/test/lagrange/webhooks/endpoint_secret_test.exs`; then declare both attributes secret on `Lagrange.Webhooks.Endpoint`, reveal in `signing_secrets/1` and `RotateSecret`, return the generated secret in action metadata, and write the in-place data migration (D6). Verify both scenarios and `test/lagrange/webhooks/*_test.exs`. Oracle: a `RotateSecret` that copies the stored ciphertext into `previous_secret` fails AAD on reveal and fails S2's overlap check. {tokens: 45000}

## 4. Docs

- [ ] 4.1 Write `packages/lagrange_resource/usage-rules/secrets.md`: declaring `secrets do`, `reveal/2`, what the product writes versus gets, the key variable, backup of the key, and rotation; add the `LAGRANGE_SECRET_KEY` row to the kernel's operator docs and both `CHANGELOG.md` entries. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 10000}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate encrypt-connection-credentials-at-rest --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
