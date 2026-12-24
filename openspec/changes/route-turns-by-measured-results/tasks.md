## 1. Measure

- [ ] 1.1 Write `coding-loop/FR-172/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/route_test.exs` from fixture run events; red with no `Lagrange.Loop.Route`. Then add `Lagrange.Loop.Route.Classes` (design D4) and `Lagrange.Loop.Route.table/2`, reusing the first-pass and repair rollup of `Lagrange.Loop.Status.metrics/1`. Verify S1 to S4 and the existing metrics tests. Fault-injection plan: count closed instead of accepted tasks; S1 and S2 fail on the cost. Oracle: a table that ignores parked spend passes S1 and fails S2. {tier: standard}

## 2. Choose

- [ ] 2.1 Write `coding-loop/FR-173/S1` to `S6` first in the same file; red with no `choose/2`. Then add `Lagrange.Loop.Route.choose/2` by design D3 and call it at coder and planner session start, writing the run event. Verify S1 to S6. Fault-injection plan: drop the margin; S2's first start runs on B and fails. Oracle: a choice that reads the clock passes S1 to S5 and fails the replay of S6.
- [ ] 2.2 Write `coding-loop/FR-173/S7` first in `packages/lagrange_loop/test/lagrange/loop/tune_test.exs`; red while `Tune` steps the model. Then add the guard of design D5 to `Lagrange.Loop.Tune` and skip the `coding-loop/FR-063` cheaper-model step for routed roles. Verify S7 and the existing tune tests. Fault-injection plan: remove the guard; S7 sees a model step. Oracle: a guard keyed on the radius instead of the role passes S7 and fails the reviewer case in the existing tune tests. {tier: standard}

## 3. Show

- [ ] 3.1 Write `coding-loop/FR-174/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/status_metrics_test.exs` and the MCP tool test; red with no routing table. Then add the table to `status`, `metrics --json` and the `metrics` tool from the one computation of `coding-loop/FR-069`. Verify S1 and S2. Fault-injection plan: compute the status table separately with a window of 20; S2's equality fails. Oracle: a table without the unit column passes S1's row count and fails its unit assertion. {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate route-turns-by-measured-results --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
