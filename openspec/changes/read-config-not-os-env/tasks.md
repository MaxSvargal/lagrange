## 1. Keys

- [ ] 1.1 Identity base URL and sender read `config :lagrange_platform` keys, falling back to the OS variable for one pin. Verify: test keyed `platform/FR-070/S1`; oracle: the link URL.
- [ ] 1.2 Metering deidentification key is a config key checked at boot. Verify: test keyed `platform/FR-070/S2`; oracle: boot message and no partial deletion.
- [ ] 1.3 `Lagrange.Billing.Rates` reads `Lagrange.Billing, rates:` first, then the old key. Verify: billing rates test with each key set.

## 2. Gate

- [ ] 2.1 `env_reads/1` counts `Lagrange.Config` reads; OS-env reads outside the exempt paths are reported. Verify: tests keyed `testing/FR-291/S1`, `S2`; oracle: reported rows.
- [ ] 2.2 Rewrite every `surface.baseline`. Verify: `mix precommit` package_surface step reports no drift. {no-behavior: baseline data}
