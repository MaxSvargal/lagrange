## 1. Move

- [ ] 1.1 The five near-identical rules into gatehouse, config as data. Verify: the moved tests pass in `packages/gatehouse`, and `mix precommit` reports the same findings on Lagrange before and after. {no-behavior: move}
- [ ] 1.2 `owner_lookup` and `test_hygiene` shared core. Verify: same as 1.1. {no-behavior: move}
- [ ] 1.3 Gatehouse CHANGELOG Unreleased and usage rules. Verify: `mix precommit` passes. {no-behavior: docs}
