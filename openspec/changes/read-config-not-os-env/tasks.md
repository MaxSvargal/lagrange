## 1. Keys

- [ ] 1.1 Pin the existing identity reads with a test: the base URL comes from config with no `IDENTITY_BASE_URL` in the OS env. Verify: test keyed `platform/FR-070/S1`; oracle: the link URL.
- [ ] 1.2 `boot!/0` checks `identity_base_url`, `identity_from` and the deidentification `key:` (>= 32 bytes) and raises once naming each failing key. Verify: tests keyed `platform/FR-070/S2`, `S3`; oracle: the raised message lists every key; no tenant deletion runs.
- [ ] 1.3 `Lagrange.Billing.Rates` reads `Lagrange.Billing, rates:` first, then the old key; both set logs one warning. Verify: test keyed `platform/FR-070/S4`; oracle: the converted amount uses the new key's rate.

## 2. Gate

- [ ] 2.1 `env_reads/1` counts `Lagrange.Config` reads; OS-env reads outside the exempt paths are reported; reads are found in the AST, so string text never counts. Verify: tests keyed `testing/FR-291/S1`, `S2`, `S3`; oracle: reported rows.
- [ ] 2.2 Rewrite every `surface.baseline`. Verify: `mix precommit` package_surface step reports no drift. {no-behavior: baseline data}
