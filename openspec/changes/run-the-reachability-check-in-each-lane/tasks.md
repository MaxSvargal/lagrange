## 1. The incremental mode

- [ ] 1.1 Write `verification/FR-1365/S1` and `S2` first in `packages/gatehouse/test/gatehouse/reachability_incremental_test.exs` over a fixture product with two resources and one LiveView; S1 is red on the base, where the commit gate has no reachability step. Then add the mode of design D1 to D3 and its commit gate step. Oracle: a scope of touched modules alone misses the callee of a deleted caller; a full walk at the commit gate fails S2. {tokens: 80000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/reachability_incremental_test.exs` green, S1 red on the base.

## 2. Figures and gates

- [ ] 2.1 Before 1.1 lands, count the reachability findings that RESHER lanes first met at the train in the 14 days before, and time the full walk on the loop host, and record both under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the command are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard}
- [ ] 2.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate run-the-reachability-check-in-each-lane --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
