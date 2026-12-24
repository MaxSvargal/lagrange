## 1. The finding at approval

- [ ] 1.1 Write `verification/FR-1362/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/graph_unresolvable_test.exs` over change fixtures in a temporary tree; both are red on the base, where the graph check reports nothing for them. Then add the `unresolvable` kind of design D2 to the graph check. Oracle: a cycle walk without a visited set loops forever on S2; a check that reads only the draft's own edges misses the approved change's edge back. {tokens: 80000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/graph_unresolvable_test.exs test/gatehouse/open_spec/graph_check_test.exs` green, S1 and S2 red on the base.

## 2. The recheck in the watch

- [ ] 2.1 After 1.1, write `coding-loop/FR-572/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/never_resolves_test.exs`, then add the recheck of design D3, the item of D4, the wait-line words, `never_hours` in `Lagrange.Loop.Config` and the `metrics` count. Oracle: an item keyed by change alone closes the cycle item when the withdrawn edge is dropped. {tokens: 80000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/never_resolves_test.exs test/lagrange/loop/watch_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 Before 2.1 lands, count the waiting changes on the RESHER and Lagrange watches whose blockers the rule of design D2 calls permanent, and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the command are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate flag-a-wait-that-can-never-resolve --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
