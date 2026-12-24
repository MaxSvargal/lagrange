## 1. Held lane (`coding-loop/FR-1888`)

- [ ] 1.1 Write `coding-loop/FR-1888/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_held_lane_test.exs` over a fake lane starter, fake lane reports and a fake clock; all are red on the base. Then add the two templates, the held pass after `form/3`, the one-lane-per-entry record, the requeue and the alert. {tokens: 60000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_held_lane_test.exs` green (check host).
  Fault-injection: start a second lane for an entry already holding one (caught by S1); drop the entry's approvals on requeue (caught by S3); start a lane with the window closed (caught by S4); omit the failed-steps block from the brief (caught by S2).
  Caught-by: `coding-loop/FR-1888/S1` to `S4`.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate let-a-held-train-entry-launch-its-own-lane --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
