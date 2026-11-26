## 1. Heal

- [ ] 1.1 Write `coding-loop/FR-881/S1`, `S2`, `coding-loop/FR-882/S1`, `coding-loop/FR-883/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/heal_diverged_base_test.exs` (a scratch upstream and clone, commits by the runner identity and by a person); every scenario is red on the base, which only opens an orchestrator item. Then carry each local-only commit's author in the diverged result of `packages/lagrange_loop/lib/lagrange/loop/git.ex` and heal, choose the base and address the item in `packages/lagrange_loop/lib/lagrange/loop/watch.ex` (design D1 to D3). Verify the new file and `packages/lagrange_loop/test/lagrange/loop/watch_test.exs` pass. Oracle: a heal that moves `main` without keeping the old tip fails S2. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the base moved to the upstream but the local-only commits not put on a land branch
  Caught-by: packages/lagrange_loop/test/lagrange/loop/heal_diverged_base_test.exs -- "coding-loop/FR-881/S1 runner commits are rebuilt and the base follows the mirror"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- a person's local commit healed like a runner's
  Caught-by: packages/lagrange_loop/test/lagrange/loop/heal_diverged_base_test.exs -- "coding-loop/FR-883/S1 a person's commit keeps the base and asks the person"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- a new run started on the local commit during a divergence
  Caught-by: packages/lagrange_loop/test/lagrange/loop/heal_diverged_base_test.exs -- "coding-loop/FR-882/S1 a run started during a divergence takes the upstream"

## 2. Gates

- [ ] 2.1 Run the lane gate on the check host, `mix gatehouse.openspec.check` and `openspec validate heal-a-diverged-loop-base --strict`. Verify each exits 0. {after: 1.1} {no-behavior: gate runs; no logic} {tokens: 8000}
- [ ] 2.2 After the loop host runs this code for a week, record each divergence with its minutes to heal against the proposal's baseline in `docs/agents/measurements.md` as MEASURED. {after: 2.1} {no-behavior: a measurement} {tokens: 5000}
