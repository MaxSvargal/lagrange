## 1. The drill acts only on its copy (`coding-loop/FR-10314`)

- [ ] 1.1 Refuse on an OS user or repo database that is not the copy's, run every Ash call of the drill on its own repo, and detect an alert open before the fault (`coding-loop/FR-10314/S1`, `coding-loop/FR-10314/S2`). Verify: `mix test test/lagrange/loop/drill_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 40000} {subject: Bind a fault drill to its copy}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/drill.ex -- `same_user/2` accepts any OS user, and the alert poll counts only alerts inserted after the injection
  Caught-by: packages/lagrange_loop/test/lagrange/loop/drill_test.exs -- `coding-loop/FR-10314/S1` "a drill run by another OS user than the copy's is refused" and `coding-loop/FR-10314/S2` "an alert open before the fault is detected at the injection" fail
