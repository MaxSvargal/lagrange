## 1. Plan

- [ ] 1.1 After SCR-001 is answered, list each testing requirement with its subject by design D1 and switch this change to the `lagrange` schema with REMOVED and ADDED deltas for the moved requirements. Verify: `openspec validate split-the-gates-out-of-the-testing-capability --strict` passes.
  {no-behavior: planning only}

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.openspec.ids` and `mix openspec.check`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
