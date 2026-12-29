## 1. The class table

- [x] 1.1 Add `Ops.Gates.classes/0` and `fan_out/1`, apply them to `precommit` and `prepush`, and slot `source_rules` and `openspec.check` in `prepush`; verify `testing/FR-1116/S2`.
  Fault-injection: ops/lib/gates.ex -- replaced the `fan_out` calls with the identity
  Caught-by: ops/test/gates/read_only_beside_test.exs -- S2 failed for both gates (the read-only steps did not start together)
- [x] 1.2 Fail when a static step has no class or a class names no step; verify `testing/FR-1116/S1`.
  Fault-injection: ops/lib/gates.ex -- deleted the `check_comments` row from the table
  Caught-by: ops/test/gates/read_only_beside_test.exs -- S1 failed naming it

## 2. Gates

- [x] 2.1 {no-behavior: gate} Run `mix precommit`, `mix openspec.ids.check`, `mix openspec.check` and `openspec validate run-the-read-only-gate-steps-side-by-side --strict`; oracle: all report no finding. {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.

## 3. Measurement

- [x] 3.1 {no-behavior: measurement} Time `mix precommit --all` before and after on one machine; oracle: the after time is below the before time with the same step results.
  Measured on the author's Mac, 2026-11-08: before 261 s with the package builds cold (`boundary.packages` 235 s) and 68 s with them warm; after 50 to 52 s in three warm runs, the same steps passing.
- [x] 3.2 {no-behavior: measurement} Run `mix prepush` on the loop host at a commit that carries this change and record the wall time against 1663 s; oracle: the total falls and the step order, exit code and `_build/prepush.passed` row are unchanged. {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
  Open: UNMEASURED. A local `mix prepush` is not run.
