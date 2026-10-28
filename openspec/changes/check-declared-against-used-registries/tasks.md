## 1. Step

- [ ] 1.1 `Gatehouse.Registries`, its baseline and report-then-ratchet mode. Verify: `--write` on Lagrange writes the first baseline; a second run passes. {no-behavior: baseline rows}

## 2. Adapters

- [ ] 2.1 Oban queues by extension. Verify: test keyed `testing/FR-307/S1`; oracle: the named worker and extensions.
- [ ] 2.2 Config keys, with product reads from the canary. Verify: test keyed `testing/FR-307/S2`; oracle: the key and location.
- [ ] 2.3 Env vars against the env template, with `ci_env:`. Verify: test keyed `testing/FR-307/S3`; oracle: the variable.
- [ ] 2.4 Test subjects. Verify: test keyed `testing/FR-307/S4`; oracle: the file and module.
- [ ] 2.5 Usage rules: enabling the step in a product. Verify: `mix precommit` passes. {no-behavior: docs}
