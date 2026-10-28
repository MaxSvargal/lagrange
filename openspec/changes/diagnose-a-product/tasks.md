## 1. Doctor

- [ ] 1.1 The boot-check runner returns every result with its fix text; `boot!/0` raises on the first failure as before. Verify: test keyed `platform/FR-073/S1`; oracle: the result list for a product with two broken keys.
- [ ] 1.2 `mix lagrange.doctor` with `--json`, `--env` and `--skip`. Verify: tests keyed `platform/FR-073/S2`, `S3`; oracle: exit status and the decoded JSON.
- [ ] 1.3 `mix host.deploy` runs the doctor before the slot switch. Verify: a rehearsal deploy with a missing key stops before the switch, naming the key.
- [ ] 1.4 Usage rules and CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
