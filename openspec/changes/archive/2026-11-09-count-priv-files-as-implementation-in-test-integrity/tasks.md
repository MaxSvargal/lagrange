## 1. The priv rule

- [x] 1.1 Write `verification/FR-1002/S4` and `S5` first in `packages/gatehouse/test/gatehouse/source_rules/test_integrity_test.exs`; S4 is red on `main`. Then count a changed `priv/` file outside `test*` and `fixtures` entries as an implementation change. Verify S1 to S5 pass.
- [x] 1.2 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
