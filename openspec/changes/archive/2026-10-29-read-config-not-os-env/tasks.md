## 1. Keys

- [x] 1.1 Pin the existing identity reads with a test: the base URL comes from config with no `IDENTITY_BASE_URL` in the OS env. Verify: test keyed `platform/FR-070/S1`; oracle: the link URL.
  - Decided 2026-10-29: the FR-070 tests sit beside the FR-068 boot checks in `lagrange_model_access/test/lagrange/model_access/boot_check_test.exs`; S1 maps a base URL no OS variable can hold, so the link proves config is the source.
- [x] 1.2 `boot!/0` checks `identity_base_url`, `identity_from` and the deidentification `key:` (>= 32 bytes) and raises once naming each failing key. Verify: tests keyed `platform/FR-070/S2`, `S3`; oracle: the raised message lists every key; no tenant deletion runs.
  - Decided 2026-10-29: each check calls the existing reader and reports its raise message, so the boot and the lazy raise name a key the same way; `DeidentifyTenantRecords.key/0` is public for it, and its short-key message now names the config key.
  - Decided 2026-10-29: the starter template sets the three keys in `dev.exs` and maps `IDENTITY_BASE_URL`, `IDENTITY_FROM` and `METERING_DEIDENTIFICATION_KEY` in `runtime.exs` for prod with `System.get_env`, so a release missing several reaches the one boot raise listing all of them.
  - Fault injection: reading the old key first turns FR-070/S4 red.
- [x] 1.3 `Lagrange.Billing.Rates` reads `Lagrange.Billing, rates:` first, then the old key; both set logs one warning. Verify: test keyed `platform/FR-070/S4`; oracle: the converted amount uses the new key's rate.
  - Decided 2026-10-29: the warning fires only when both keys are set, as the scenario says; a product still on the old key alone boots silently for this pin.

## 2. Gate

- [x] 2.1 `env_reads/1` counts `Lagrange.Config` reads; OS-env reads outside the exempt paths are reported; reads are found in the AST, so string text never counts. Verify: tests keyed `testing/FR-291/S1`, `S2`, `S3`; oracle: reported rows.
  - Decided 2026-10-29: gatehouse stays product-neutral. A call `X.Config.<env read>` counts unless `X.Config` is the package's own `<Root>.Config`; an OS read is `System.get_env/fetch_env/fetch_env!` or `X.Env.get/all`. The exempt list is `os_env_exempt:` globs in the `package_surface:` section of `.gatehouse.exs`, which also holds gatehouse itself (tooling), every `lib/lagrange/test_kit/**` (test kit) and `lagrange_resource/lib/lagrange/env.ex` (the OS-env wrapper). OS reads are reported rows, not baseline rows: none exist outside the list.
- [x] 2.2 Rewrite every `surface.baseline`. Verify: `mix precommit` package_surface step reports no drift. {no-behavior: baseline data}
  - Decided 2026-10-29: only the `env` rows are rewritten. A full `--write` also adds about 1,000 pre-existing `unused`/`option` rows the step already reported before this change; those belong to the package-surface lane, so this change leaves them.
