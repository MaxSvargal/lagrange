## 1. Audit

- [ ] 1.1 The `deps.audit` step with `deps.accepted`. Verify: tests keyed `testing/FR-297/S1`, `S2`; oracle: the unaccepted advisory id in the output.
- [ ] 1.2 The SBOM release step. Verify: a release build leaves a `bom.json` listing every locked package.
- [ ] 1.3 Gatehouse usage rules and CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
