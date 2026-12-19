## 1. The drill acts only on its copy (`coding-loop/FR-10314`)

- [ ] 1.1 Refuse on an OS user or repo database that is not the copy's, run every Ash call of the drill on its own repo, and detect an alert open before the fault (`coding-loop/FR-10314/S1`, `coding-loop/FR-10314/S2`). Verify: `mix test test/lagrange/loop/drill_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 40000} {subject: Bind a fault drill to its copy}
