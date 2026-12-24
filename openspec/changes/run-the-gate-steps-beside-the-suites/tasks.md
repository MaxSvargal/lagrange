## 1. The scheduler and the gate table

- [x] 1.1 Add `suites:` and `slot:` to `Gatehouse.Step`, wrap a slotted step in the lane pool unit and the machine seat in `Gates.timed`, and let `Table` list a suites step's needs by name and exempt it from the static-step edge check; verify `testing/FR-1115/S1` to `S4`.
  Fault-injection: made `timed` ignore `slot`; S3 (pool of one, seat of one) failed in both tests. Removed the `step.suites` clause in `Table.static_steps`; the S2 table-check test failed.
  Caught-by: `test/gatehouse/gates_beside_test.exs`.

## 2. Lagrange's prepush list

- [x] 2.1 Take `affected` off the chain with `needs: [compile, build writers]`, mark it `suites: true`, put the steps that read no build beside it, and give the OS-process steps `slot: "step"`; verify `testing/FR-1115/S1` to `S3` over the real list with sleep runs.
  Fault-injection: made `stage_needs` return the old `checked` list; S1 failed (`affected` waited on every static step). Made it return only `compile`; S1 failed on the needs assertion.
  Caught-by: `ops/test/gates/beside_suites_test.exs`.
- [x] 2.2 Narrow `static_independence_test` to the stages that wait on the static steps, and amend `make-the-gates-agree` S1 to match; verify `testing/FR-939/S1`.
  Caught-by: `ops/test/gates/static_independence_test.exs`.

## 3. Gates

- [ ] 3.1 {no-behavior: gate} Run `mix precommit`, `mix openspec.check` and `openspec validate run-the-gate-steps-beside-the-suites --strict`; oracle: all three report no finding. {tier: standard}

## 4. Measurement

- [ ] 4.1 {no-behavior: measurement} Run `mix prepush` on the loop host at a commit that carries this change and record the wall time against 1663 s (`affected` 999 s); oracle: the total falls by about the time of the steps now beside the suites and the printed step order, exit code and `_build/prepush.passed` row are unchanged. {tier: standard}
  Open: UNMEASURED. The brief forbids a local `mix prepush`, and the loop host run follows the commit.
