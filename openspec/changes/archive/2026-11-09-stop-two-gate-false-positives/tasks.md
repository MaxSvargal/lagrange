## 1. Hook files count as implementation

- [x] 1.1 Count hook files as code. Write `verification/FR-1002/S6` first in `packages/gatehouse/test/gatehouse/source_rules/test_integrity_test.exs`, red against the current rule. Then make `implementation?/1` accept a path under `.githooks/`. Verify S1 to S6. Oracle: an existing test changed with a `.githooks/` file finds nothing; S2 and S5 still block.
  Fault-injection: `test_integrity.ex` -- without the `.githooks` clause; ran, S6 failed, restored, green.
  Caught-by: `verification/FR-1002/S6 an agent's test edit with a changed hook file and no lib file passes`.

## 2. Base follows its upstream

- [x] 2.1 Follow the upstream. Write `verification/FR-1003/S6` first in `packages/gatehouse/test/gatehouse/base_ref_test.exs`, red against the current fork. Then make `Gatehouse.Base.fork/2` merge-base with `<ref>@{upstream}` when it exists and contains the ref. Verify the base_ref tests. Oracle: a ref behind its upstream leaves out what landed upstream; a ref with local commits the upstream lacks is used as before.
  Fault-injection: `base.ex` -- merge-base with `ref` instead of `compare_ref(root, ref)`; ran, S6 failed, restored, green.
  Caught-by: `verification/FR-1003/S6 leaves out what landed on the upstream while the ref stayed behind`.

## 3. Gates

- [x] 3.1 Run the gates. Run `mix precommit`, `mix openspec.check` and `openspec validate stop-two-gate-false-positives --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
