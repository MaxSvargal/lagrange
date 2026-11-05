## 1. Tier inputs (`testing/FR-1041`)

- [x] 1.1 Add `inputs:` to the `integration_docker` and `gateway_wire` entries of `ops/tiers.exs`, as the table in design.md Decision 2 lists them, and make `Ops.TierLanes.gate/1` raise naming the tag when a gate entry lacks one of its dirs. Done when `ops/test/tier_inputs_test.exs` grades `testing/FR-1041/S3` green.
- [x] 1.2 Key each tagged file in `due_tier/3` over the graph with its directory's inputs added to `globals`, and hand the same graph to `Affected.selection/3`. Done when `ops/test/tier_inputs_test.exs` grades `testing/FR-1041/S1`, `S2` and `S4` green against a fixture store, with no container started.
- [x] 1.3 Regenerate the derived tier table `testing/FR-031` keeps. Done when `mix precommit` is green on the docs steps. The table in `docs/agents/testing.md` has no inputs column and no generator, so nothing changed; the docs steps are green.

## 2. Every suite records (`testing/FR-1040`)

- [ ] 2.1 Make `Gatehouse.Tests.Lanes` fail a green lane none of whose files' keys holds a pass or a skip after it exits, naming `<app>/test/test_helper.exs`. Done when `packages/gatehouse/test/gatehouse/tests/recorded_suites_test.exs` grades `testing/FR-1040/S2` and `S3` green over a scratch project.
- [ ] 2.2 Call `Gatehouse.Tests.Recorder.attach()` before `ExUnit.start/1` in the helpers of `lagrange_host`, `ops`, `gatehouse` and `gatehouse_openspec`. Done when `ops/test/recorded_suites_test.exs` grades `testing/FR-1040/S1` green by running one plain `lagrange_host` file under a run file and finding its key in the store.
- [ ] 2.3 Check that the scratch-project runs in `gatehouse`'s own suite record nothing into the parent store. Done when a `mix test` of `packages/gatehouse` under a fresh run file leaves no key or duration of a scratch file in that store, read with `ls` on the store directory.

## 3. Full-run triggers (`testing/FR-001`)

- [ ] 3.1 Add `ops/lib/lanes.ex`, `ops/lib/tier_lanes.ex` and `ops/tiers.exs` to `.gatehouse.exs` `tests: [globals:]`, and hash the evaluated `tests:` keyword into every key as one entry. Done when `packages/gatehouse/test/gatehouse/tests/closure_triggers_test.exs` grades `testing/FR-001/S5` and `S6` green.
- [ ] 3.2 Scan each app's `test/test_helper.exs` for references and reach from it in `closure_in/2`. Done when `closure_triggers_test.exs` grades `testing/FR-001/S4` green, and `mix test.affected --dry-run --since HEAD~1` after touching a test kit module the `lagrange_host` helper does not call selects no `lagrange_host` file.

## 4. Template build seed (`testing/FR-1042`)

Starts after `lane/template-race` lands on `main`.

- [ ] 4.1 Measure the first template build on `main` with `_build/template` removed, outside any prepush, and record the seconds and the compiled dependency count in design.md Decision 4. Done when design.md holds both numbers. If the build compiles no hex dependency, close this group as cut and say so in design.md.
- [ ] 4.2 Add the template build path of `packages/lagrange_kernel` as a seed target in `Ops.Lanes.prepare/2`, seeded from that package's `_build/test` under `testing/FR-934`. Done when `ops/test/template_seed_test.exs` grades `testing/FR-1042/S1`, `S2` and `S3` green against fixture build trees.

## 5. Lane budget (decision only)

- [ ] 5.1 With the orchestrator's go-ahead and no other heavy run on the machine, run `mix test.lanes --full` over one fixed package at `GATEHOUSE_TEST_LANES=1` and `2` beside one concurrent prepush, and record both wall times, any lane failure, and the decision in design.md Decision 5. Done when design.md names the units chosen and why. A change to the budget is its own change.

## 6. Whole change

- [ ] 6.1 Hand the orchestrator two landings in a row whose only difference is a file under `docs/`. Done when the second landing's log prints `0 of N test files selected` for the plain lanes and every gate tier lane prints that its tagged files are recorded passing.
