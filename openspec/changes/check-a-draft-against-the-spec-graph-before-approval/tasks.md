## 1. The graph check

- [x] 1.1 Write `verification/FR-1343/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/graph_check_test.exs` on a fixture tree with a git history. Then add `Gatehouse.OpenSpec.GraphCheck`, the facade of design D1, the stale delta of D2 and the task `mix gatehouse.openspec.graph_check` with `--json`. Oracle: comparing texts instead of commits flags `f`'s intended edit; a facade that drops the overlap finder misses S1's `overlap`.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/graph_check_test.exs test/gatehouse/open_spec/citations_test.exs test/gatehouse/open_spec/backed_edges_test.exs` green, S1 red on the base.
  Fault-injection: `graph_check.ex` dropped `overlap` from the check list / compared the delta's text with the living text instead of commits
  Caught-by: `graph_check_test.exs` `verification/FR-1343/S1` / "an intended edit written after the landing is not stale"
- [x] 1.2 After 1.1, write `verification/FR-1345/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/graph_placement_test.exs`, then add the placement of design D4. Oracle: a match on the bare word `gatehouse` flags the product's own requirement in S1.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/graph_placement_test.exs` green.
  Fault-injection: `graph_placement.ex` matched the bare word `gatehouse` (case-insensitive) in place of the namespace pattern
  Caught-by: `graph_placement_test.exs` `verification/FR-1345/S1`

## 2. Contradictions and the split

- [ ] 2.1 After 1.1, write `verification/FR-1344/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/graph_contradictions_test.exs` with a recording fake judge. Then add the candidates, the judge call and the cache of design D3. Oracle: a judge whose quote is not in the text still blocks; S1 fixes a quote and asserts it; a cache keyed by ids alone asks no model after a text edit. {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/graph_contradictions_test.exs` green.
- [ ] 2.2 After 1.1, write `verification/FR-1346/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/graph_split_test.exs`, then add the split and `--write-split` of design D5. Oracle: a split that leaves 2.1 only in A fails S1; one that writes an empty part fails S2. {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/graph_split_test.exs` green, and `openspec validate` strict on both written parts in the test.

## 3. The steward

- [ ] 3.1 After 1.1 and 2.2, write `coding-loop/FR-565/S1` to `S3` and `coding-loop/FR-566/S1` first in `packages/lagrange_loop/test/lagrange/loop/steward_approve_clean_test.exs` with `Lagrange.Loop.Test.StewardCase`. Then add the `approve_clean` entry and the sweep of design D6 to `Lagrange.Loop.Steward`. Oracle: approving on no blocking finding approves `g` in S2; a sweep without reported keys adds a second entry in `FR-566/S1`. {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_approve_clean_test.exs test/lagrange/loop/steward_policy_test.exs test/lagrange/loop/steward_identity_test.exs` green.

## 4. Figures and gates

- [ ] 4.1 After 2.1, run the graph check on every open change of Lagrange, record the findings by kind, the two contradictions of the proposal and the time per draft under this task and in `docs/agents/measurements.md` as `MEASURED <date>`, and count the drafts approved by a person in the 14 days before. Verify: the figures and commands are written here. {no-behavior: a measurement} {tier: standard}
- [x] 4.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate check-a-draft-against-the-spec-graph-before-approval --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
  Verify: `mix precommit`, `mix gatehouse.openspec.ids` (0 collisions), `mix openspec.check`, `mix gatehouse.openspec.check` and `openspec validate check-a-draft-against-the-spec-graph-before-approval --strict` each exit 0 on 8d29a371 with this tick.
