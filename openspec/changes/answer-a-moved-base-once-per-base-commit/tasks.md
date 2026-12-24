## 1. One answer per base commit (`coding-loop/FR-2049`)

- [ ] 1.1 Write `coding-loop/FR-2049/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/settle_test.exs` over fixture runs and fixture base commits; S1 and S2 are red on the base, where `base_moved/4` (`packages/lagrange_loop/lib/lagrange/loop/settle.ex:137`) answers every pass. Then record the base commit on the `settled` event, count earlier answers of the task on that commit before answering, and open the alert through the inbox. {tier: standard}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/settle.ex -- count answers by change and task only, not by base commit; S2's pass on commit B records no answer and fails.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/settle.ex -- count the derived retry as a merge answer; S3 records no answer and fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/settle_test.exs` green on the 178 lane gate. {tokens: 30000}

## 2. Gates and the probe

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate answer-a-moved-base-once-per-base-commit --strict` and the 178 lane gate's precommit and `affected`. Verify each exits 0. {after: 1.1} {tokens: 8000} {tier: standard}
- [ ] 2.2 {probe} {no-behavior: a measurement} After landing, run the probe of the proposal's `## Metric` on the loops host and write the `Probe-result:` note here beside the 2026-12-02 figures. Verify: dated after the newest commit of this change, `exit 0`. {after: 2.1} {tokens: 3000} {tier: standard}
