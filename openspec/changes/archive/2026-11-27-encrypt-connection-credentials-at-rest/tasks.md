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
- [x] 1.3 Write `platform/FR-281/S2` first; then add `reveal/2`, `reveal!/2`, `declared/1`, the error struct and the telemetry event (D3). Verify S2 with a telemetry and log capture. Oracle: putting the value in the telemetry metadata or in the error message fails S2's "no event, log line or metadata holds" check. {tokens: 25000}
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/resource/secrets_test.exs` (9 tests). The error struct landed with 1.1, where `FR-279/S2` needed it.
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/secrets/reveal.ex -- the opened value added to the telemetry metadata as `value:`
  Caught-by: packages/lagrange_resource/test/lagrange/resource/secrets_test.exs:265 -- "reveal returns the value, and one event names who asked without it"
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/secrets/reveal.ex -- `Logger.warning` of the reveal result
  Caught-by: packages/lagrange_resource/test/lagrange/resource/secrets_test.exs:266 -- same test; an `info` line is below the suite's `:warning` level and is not seen

## 2. The key and rotation

- [x] 2.1 Write `platform/FR-280/S1` and `S2` first in `packages/lagrange_kernel/test/lagrange/platform_kernel_secret_key_test.exs`; then add the config row and the `secret_key` boot check to `Lagrange.PlatformKernel`, and the suite key to the kernel's test config (D4). Verify both scenarios and the existing `platform_kernel` tests. Oracle: a check that only tests presence passes the 16-byte key and fails S2. {tokens: 20000}
  Verify: `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/platform_kernel_secret_key_test.exs test/lagrange/mailer_boot_check_test.exs` (7 tests). The module is `Lagrange.Platform.Kernel`; the suite key is in both `suite/0` and the kernel's `config/config.exs`. `Key.check/2` names the variable, so a bad `LAGRANGE_SECRET_PREVIOUS_KEY` is named as itself. The mailer test's exact-list match on `boot_checks/0` became a key lookup.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_kernel.ex -- the check tested only that a key is present
  Caught-by: packages/lagrange_kernel/test/lagrange/platform_kernel_secret_key_test.exs:36 -- "a production boot with a 16-byte key stops, naming the variable and the length"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_kernel.ex -- `boot_checks/0` without `secret_key:`
  Caught-by: packages/lagrange_kernel/test/lagrange/platform_kernel_secret_key_test.exs:54 -- "the kernel declares the check, and the suite key passes it"
- [x] 2.2 Write `platform/FR-282/S1` and `S2` first in `packages/lagrange_resource/test/lagrange/resource/secrets_reencrypt_test.exs`; then lift the algorithm of `Lagrange.Hosting.ReencryptCredentials` into `Lagrange.Resource.Secrets.Reencrypt` and the `mix lagrange.secrets.reencrypt` task (D5). Verify both scenarios. Oracle: a rewrite that writes a value it could not decrypt changes the K3 row and fails S2; a rewrite that re-encrypts values already under K2 reports non-zero on the second run and fails S1. {tokens: 35000}
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/resource/secrets_reencrypt_test.exs` (3 tests). Each table is rewritten on its resource's own repo; the report names resource, attribute and id. The tables are read directly, so the role must be one row-level security admits, as for `ReencryptCredentials`.
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/secrets/reencrypt.ex -- a value that opened under neither key was resealed and written
  Caught-by: packages/lagrange_resource/test/lagrange/resource/secrets_reencrypt_test.exs:138 -- "a value under a third key is left byte-identical and reported by resource and id"
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/secrets/reencrypt.ex -- a value already under the current key was resealed and counted as rewritten
  Caught-by: packages/lagrange_resource/test/lagrange/resource/secrets_reencrypt_test.exs:121 -- "a rotation rewrites both resources' secrets to the new key, and a second run rewrites none"

## 3. Webhook secrets

- [x] 3.1 Write `webhooks/FR-007/S1` and `S2` first in `packages/lagrange_kernel/test/lagrange/webhooks/endpoint_secret_test.exs`; then declare both attributes secret on `Lagrange.Webhooks.Endpoint`, reveal in `signing_secrets/1` and `RotateSecret`, return the generated secret in action metadata, and write the in-place data migration (D6). Verify both scenarios and `test/lagrange/webhooks/*_test.exs`. Oracle: a `RotateSecret` that copies the stored ciphertext into `previous_secret` fails AAD on reveal and fails S2's overlap check. {tokens: 45000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/webhooks/endpoint_secret_test.exs test/lagrange/promoted/deliver_signed_webhooks` (15 tests). The webhook tests live in `promoted/deliver_signed_webhooks`; `endpoints_test.exs` reads the shown secret from `__metadata__.secret`. The sealing is `Lagrange.Webhooks.SealSecrets`, called by migration `20261119120001_seal_webhook_secrets` and the S1 test; rows in clear are found by their `whsec_` prefix.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/webhooks/changes/rotate_secret.ex -- the stored ciphertext of `secret` copied into `previous_secret`
  Caught-by: packages/lagrange_kernel/test/lagrange/webhooks/endpoint_secret_test.exs:91 -- "a rotation shows the new secret once, a read shows neither, and the old one still verifies" (the rotation is refused)
  Fault-injection: packages/lagrange_kernel/lib/lagrange/webhooks/seal_secrets.ex -- the sealed value never written back
  Caught-by: packages/lagrange_kernel/test/lagrange/webhooks/endpoint_secret_test.exs:64 -- "an endpoint stored in clear before the upgrade is sealed in place and signs as before"

## 4. Docs

- [x] 4.1 Write `packages/lagrange_resource/usage-rules/secrets.md`: declaring `secrets do`, `reveal/2`, what the product writes versus gets, the key variable, backup of the key, and rotation; add the `LAGRANGE_SECRET_KEY` row to the kernel's operator docs and both `CHANGELOG.md` entries. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 10000}
  Verify: `mix precommit` (`package_surface` and `source_rules` clean). The kernel's operator row is in its `usage-rules.md`, beside the config rules; the variables themselves are kernel config keys. `Reveal` joined the `telemetry_declared` row of `ops/seams.exs`. The webhook line of the kernel changelog lands with 3.1.

## 5. Gates

- [x] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate encrypt-connection-credentials-at-rest --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
  Verify: `mix precommit` green on tree bba182cfc067 (base main 016a3c9a7), `mix gatehouse.openspec.ids` (0 collisions), `mix openspec.check` and `openspec validate encrypt-connection-credentials-at-rest --strict` exit 0.
