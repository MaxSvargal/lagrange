## 1. Lane-ready gate (`coding-loop/FR-1889`)

- [ ] 1.1 Write `coding-loop/FR-1889/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_ready_test.exs` over a fixture repository with a fake step runner; all are red on the base. Then add the `lane-ready` step list in `ops/lib/gates.ex`, the gate name in `lagrange-lane-gate`, the record row and the queue refusal. {tokens: 60000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/lane_ready_test.exs` green (check host).
  Fault-injection: leave `sobelow` out of the list (caught by S2); accept a record of another tree (caught by S3); record green when a step failed (caught by S2).
  Caught-by: `coding-loop/FR-1889/S1` to `S3`.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate gate-a-lane-like-its-train-before-it-queues --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
