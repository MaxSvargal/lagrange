## 1. Tier ratchet

- [ ] 1.1 `mix gatehouse.tier --ceiling <file>` over a product tree, reading the framework from `Mix.Project.deps_paths()[:lagrange]`. Verify: tests keyed `testing/FR-293/S1`-`S5`; oracle: axonn at `ceb176b83` counts 142.
- [ ] 1.2 CHANGELOG Unreleased for gatehouse. Verify: `mix precommit` passes. {no-behavior: docs}
