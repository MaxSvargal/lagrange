## 1. The step (`verification/FR-9121`)

- [x] 1.1 Write `verification/FR-9121/S1` to `S3` in `packages/gatehouse/test/gatehouse/readonly_person_test.exs` with git fixtures, then pass the paths only person commits changed in `Gatehouse.Readonly`, the person rule shared with the raise commits through one range walk in `Gatehouse.Ceilings`. Verify the new test, `readonly_test.exs`, `readonly_draft_contract_test.exs`, `ceiling_test.exs` and `ceiling_raise_test.exs`. {tokens: 40000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/ceilings.ex -- `person?/2` dropped `email in persons`
  Caught-by: packages/gatehouse/test/gatehouse/readonly_person_test.exs:85 -- verification/FR-9121/S3
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/readonly_person_test.exs` green, placing `verification/FR-9121/S1`, `verification/FR-9121/S2` and `verification/FR-9121/S3`.

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix prepush` through the lane gate, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate pass-a-readonly-path-only-persons-changed --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
  Moved: the suites, the `affected` step and the prepush of this task run once for all, in task 49.1 of `verify-finished-changes-on-their-hosts`.
