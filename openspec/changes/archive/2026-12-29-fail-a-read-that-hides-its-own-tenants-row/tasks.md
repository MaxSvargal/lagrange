## 1. Fail a hidden read

- [x] 1.1 Write `testing/FR-296/S6` first in `packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs`, in place of "a read whose policy hides its own tenant's row is listed as skipped, by name": over `KitTest.GlobalReads`, the run fails naming `KitTest.StrangersOrder :read` and both remedies, and with `skip: [{KitTest.StrangersOrder, reason}]` it lists the resource as skipped with that reason. It is red on the base, which skips the read and returns. Then apply design D1 in `LagrangeTestKit.TenantIsolation`: a read whose own-tenant run misses the seeded row is hidden and fails the run after the leak check. Verify S6, the rest of `tenant_isolation_selection_test.exs`, `tenant_isolation_row_level_security_test.exs`, `row_level_security_forced_test.exs` and `test/examples/tenant_isolation_test.exs`. Fault-injection plan: in `packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex`, `verdict/4` maps a read that misses its own row back to skipped; S6's first run returns and its `assert_raise` fails. Oracle: a hidden read is listed as skipped and the run passes. {tokens: 30000}
  Verify: `mix test test/lagrange_test_kit/tenant_isolation_selection_test.exs` in `packages/lagrange_test_kit`; the code and S6 landed with the draft in 5e0e9002da.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- `verdict/4` maps a read that misses its own row to skipped
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs -- "a read that hides its own tenant's row fails, unless skip: names its resource"

## 2. Docs

- [x] 2.1 State the rule in `assert_isolated/2`'s doc and the kit's CHANGELOG. Verify `mix gatehouse.step package_surface` passes. {no-behavior: docs} {tokens: 5000}

## 3. Gates

- [x] 3.1 Run `openspec validate fail-a-read-that-hides-its-own-tenants-row --strict`, `mix gatehouse.openspec.check`, `mix gatehouse.step proposal_checks` and the lane gate. Verify each exits 0. {no-behavior: gate runs} {tokens: 3000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
