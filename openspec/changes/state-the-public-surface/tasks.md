## 1. Measure

- [x] 1.1 Generate the per-product list of named modules with `mix gatehouse.tier --consumers` in both products; verify `platform/FR-092/S1`; oracle: Reelsberry's list holds the 24 modules found by alias expansion.
  Fault-injection: packages/gatehouse/lib/gatehouse/graph/references.ex -- dropped `false in docs or` from the tagged flag in tier/1
  Caught-by: packages/gatehouse/test/gatehouse/tier_consumers_test.exs -- "a product naming an untagged module gets the module and each file, and nothing changes"
- [x] 1.2 Read both run starters and their callers, and record sync or async in D3; verify by the recorded answer with file and line.
  {no-behavior: a reading recorded in design.md D3}

## 2. Tag

- [x] 2.1 Sort each named module as promote or move off, and record the sort in this change; verify by a table covering both lists.
  {no-behavior: a table, sort.tsv, and its rules in design.md D6}
- [x] 2.2 Add the tags with a codemod; verify `mix gatehouse.api` and that the surface holds every module marked promote.
  {no-behavior: `tag.exs` adds 546 tags to 542 files and checks each promoted module reads at its tier; every tier it writes is the one the module had, so the 25 snapshots match unchanged}

## 3. Facade

- [x] 3.1 Add `Lagrange.Engine.Port.AgentRuns` with `%Refused{}`; verify `engine/FR-547/S1`, `S2` and `S3`; oracle: a refused start leaves no run row.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/port/agent_runs.ex -- flipped `state in RunView.terminal_states()` to `not in` in running/1
  Caught-by: packages/lagrange_engine/test/lagrange/engine/port/agent_runs_test.exs:36 -- "signalling a finished run gives the same refusal, saying the run is over"
- [x] 3.2 Add the upgrader rewriting Axonn's run calls to the facade, and tag the old starters internal; verify on a copy of Axonn with `mix compile --warnings-as-errors`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/upgrade.ex -- dropped the `move_to(zipper, call?) != :error` filter in rename_call/3
  Caught-by: packages/lagrange_kernel/test/mix/tasks/run_facade_upgrade_test.exs -- "a file that makes no such call keeps its own layout"

## 4. Flip

- [x] 4.1 Flip the `cond`, add `--surface`, and write the one breaking entry; verify `platform/FR-088/S1` and `S2` and `mix prepush` in Lagrange.
  Fault-injection: packages/gatehouse/lib/gatehouse/graph/references.ex -- gave a text moduledoc with no tier `:public` again (`true -> :public`) in tier/1
  Caught-by: packages/gatehouse/test/gatehouse/graph/references_tier_test.exs -- "a product naming a module with a text moduledoc and no tag counts one internal reference"
  Fault-injection: packages/gatehouse/lib/gatehouse/package_surface/api.ex -- dropped the expiry date from flip?/3
  Caught-by: packages/gatehouse/test/gatehouse/package_surface/api_test.exs -- "one `<package>/*` entry naming the flip covers every dropped row until its date"
  Not run: `mix prepush`, which the lane's brief forbids; `mix precommit` passes. See design.md, What task 4.1 built.
- [ ] 4.2 Reset both products' ceilings to measured counts through the upgrader; verify `mix gatehouse.tier` in each; oracle: Axonn's count is near the audited 375, and a large gap gets explained before landing.
  Deferred: edits the Axonn and Reelsberry ceilings, which this lane may not touch. Measured after 4.1 (design.md, What task 4.1 built): Axonn `13b01a9ef` names 262 against its ceiling of 167, Reelsberry `d44c8ec` 5 against 0.

## 5. Axonn's re-pin

- [x] 5.1 Tag `LagrangeWeb`, `LagrangeAdminWeb` and `Lagrange.Hosting.Routing.Allocate` `tier: :public` and regenerate the API snapshots with `mix gatehouse.api --write`; verify `mix gatehouse.tier --surface` lists the three and the web_kit, admin_kit and hosting snapshots hold them.
  {no-behavior: three tags and the snapshots `gatehouse.api --write` produced; `LagrangeWeb.Journey.RunHost` already reads public and sits in the test_kit_web `test_kit.snapshot`}
- [ ] 5.2 Confirm the products' internal-reference count falls by the number of references to `LagrangeWeb`, `LagrangeAdminWeb`, `Lagrange.Hosting.Routing.Allocate` and `LagrangeWeb.Journey.RunHost`. Verify: `mix gatehouse.tier --surface` lists all four and the count before and after is recorded. {no-behavior: a recorded count} {tier: standard}
