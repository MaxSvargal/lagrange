## 1. The rungs

- [ ] 1.1 Write `gates/FR-014/S1` to `S3` first in `packages/gatehouse/test/gatehouse/ladder_test.exs` over fixture repositories; red on `main`, which has no `land` or `nightly` gate. Then add `rungs:` to steps, `land` and `nightly` gate names in `gatehouse.run`, the preset's assignment, and `Gatehouse.Ladder` with `mix gatehouse.ladder` by design D1. Verify S1 to S3. Oracle: S2's precommit table omits `a`; a runner that ignores `rungs:` lists `a` in precommit and fails S2. {tier: standard}
  Fault-injection: `rungs:` is ignored and every step runs in every rung, and then the rungs print in alphabetical order.
  Caught-by: `packages/gatehouse/test/gatehouse/ladder_test.exs`.
- [ ] 1.2 Add the `land` and `nightly` aliases to Lagrange's `mix.exs`, assign each step of `Ops.Gates` to its rungs, and replace the tiers table of `docs/agents/gates.md` with the ladder's. Verify `mix gatehouse.ladder` prints four rungs and `mix gates.check` exits 0. {tier: standard}
  {no-behavior: configuration and docs over the runner tested in 1.1}

## 2. Scope per rung

- [ ] 2.1 Write `gates/FR-007/S1` to `S3` first in `packages/gatehouse/test/gatehouse/ladder_scope_test.exs`; red until `land` records its verdict and `nightly` writes its rows. Then record `land`'s verdict under the tree hash in the record of `testing/FR-1033` by design D2, make `nightly` read the note of `gates/FR-010` for its keyless suite, and write `nightly` rows under its own gate name. Verify S1 to S3. Oracle: S2 passes with no test run and names `land`; recording the verdict under the head sha instead of the tree hash misses a rebased head with the same tree and fails S2. {tier: standard}
  Fault-injection: the verdict is keyed by commit sha, and then `nightly` rows are written under `prepush`.
  Caught-by: `packages/gatehouse/test/gatehouse/ladder_scope_test.exs`.

## 3. Budgets

- [ ] 3.1 Write `gates/FR-008/S1` and `S2` first in `packages/gatehouse/test/gatehouse/ladder_test.exs`; red on `main`, which writes no `total` row. Then add the `total` row in `Gatehouse.Catches` by design D3 and the over-budget warning. Verify S1 and S2. Oracle: S2 exits 0 and names the three slowest steps in order; summing step seconds instead of wall time reports 2.4 s for a 1.1 s run and fails S1's equality with the measured wall time within 0.2 s. {tier: standard}
  Fault-injection: the total row records the sum of step seconds, and then the slowest steps are listed in run order.
  Caught-by: `packages/gatehouse/test/gatehouse/ladder_test.exs`.
- [ ] 3.2 Write `gates/FR-008/S3` and `S4` first in the same file; red until `--write` exists. Then add `mix gatehouse.ladder --write` by design D4. Verify S3 and S4. Oracle: S4's row is unchanged byte for byte; a writer that sets the row to the p90 unconditionally raises it to 610 and fails S4. {tier: standard}
  Fault-injection: `--write` sets the row to the p90 whatever its direction, and then failed runs count toward the p90.
  Caught-by: `packages/gatehouse/test/gatehouse/ladder_test.exs`.
- [ ] 3.3 Seed `ops/baselines/ladder.tsv` from Lagrange's ledger once 20 passing `total` rows exist for each rung, or at the proposal's Q2 targets until then, each with its `MEASURED` comment, and record the measurement in `docs/agents/measurements.md`. Verify `mix gatehouse.ladder --check` reports no budget finding.
  {no-behavior: seed data for the ratchet tested in 3.2}

## 4. Conformance

- [ ] 4.1 Write `gates/FR-009/S1` to `S3` first in `packages/gatehouse/test/gatehouse/ladder_check_test.exs` over a conforming fixture and a RESHER-shaped fixture; red on `main`. Then add `mix gatehouse.ladder --check` and run it in Lagrange's `prepush`. Verify S1 to S3. Oracle: S2 names five findings and S1 none; a hook check that only tests the hook file exists passes S2's missing `pre-push` hook only by accident and fails the S1 variant whose hook runs `mix test`. {tier: standard}
  Fault-injection: the hook check tests only that the file exists, and then a `prepush` alias holding `test` is not reported.
  Caught-by: `packages/gatehouse/test/gatehouse/ladder_check_test.exs`.
- [ ] 4.2 Write `gates/FR-009/S4` first in `packages/gatehouse/test/gatehouse/ladder_check_test.exs`; red until the canary runs the check. Then make the canary step run `mix gatehouse.ladder --check` in each product and report findings as `warned`. Verify S4. Oracle: the run exits 0 with the canary `warned`; a canary that propagates the product's exit status fails the run and fails S4. {tier: standard}
  Fault-injection: the canary passes the product's exit status through.
  Caught-by: `packages/gatehouse/test/gatehouse/ladder_check_test.exs`.

## 5. The lane worker

- [ ] 5.1 Write `coding-loop/FR-161/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_worker_test.exs`; red on `main`, which has no template. Then add `priv/claude_plugin/agents/lane-worker.md.eex` and render it in `SkillsInstall` by design D5, reading `readonly:`, `text:`, `commits: [trailers:]` and `lane_worker: [never_open:, notes:]`. Verify S1 to S3. Oracle: S2's file has neither section and S1's has both; a render that prints empty headings for unset keys fails S2. {tier: standard}
  Fault-injection: unset keys render empty sections, and then the trailer is read from `git config` instead of settings.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_worker_test.exs`.
- [ ] 5.2 Write `coding-loop/FR-162/S1` and `S2` first in the same file; red until the install compares a fresh render. Then compare against a fresh render in `--check` and add the finding to `mix gatehouse.ladder --check`. Verify S1 and S2 and `coding-loop/FR-129/S1`. Oracle: S1 reports staleness and S2 keeps the hand line; comparing only against the recorded hash misses S1 and fails it. {tier: standard}
  Fault-injection: `--check` compares with the recorded content only, and then a hand-edited file is overwritten.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_worker_test.exs`.
- [ ] 5.3 {person: add to `.gatehouse.exs` `commits: [trailers:]` with the trailer lane briefs name today and `lane_worker: [never_open:]` with the paths they forbid, as design D5 reads them} Then run `mix gatehouse.openspec.skills --agents claude` on Lagrange; verify `.claude/agents/lane-worker.md` names the trailer and `mix gatehouse.ladder --check` reports no lane-worker finding. {tier: standard}
  {no-behavior: settings a person adds to a read-only file; the render is tested in 5.1}

## 6. The brief

- [ ] 6.1 Write `coding-loop/FR-163/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_brief_test.exs`; red on `main`, whose lane reference names no `lane-worker`. Then rewrite `lagrange-orchestrator/references/lanes.md` to start lanes as `lane-worker` with the brief's fields only, by design D6. Verify S1 and S2 and the `prompt_names` step. Oracle: S2 fails naming the added line; a check that reads the whole file instead of the brief's field list flags the reference's own pointer to the protocol and fails S1. {tier: standard}
  Fault-injection: the marker search runs over the whole file, and then the trailer marker is left out of the list.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_brief_test.exs`.

## 7. Gates

- [ ] 7.1 Confirm `gates/FR-007` to `FR-009`, `gates/FR-014`, and `coding-loop/FR-161` to `FR-163` are still this change's (`mix gatehouse.openspec.id_next <capability> --peek` and the reservation file), renumbering if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate give-every-repository-one-gate-ladder-and-lane-worker --strict`. Verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}

## 8. Amendment 2026-11-18 (rules and gates review)

- [ ] 8.1 Write `gates/FR-052/S1` to `S4` first in `packages/gatehouse/test/gatehouse/gates_rung_test.exs`; red while `Gatehouse.Gates` branches on `gate == :prepush` and `gate in [:precommit, :prepush]`. Then add `Gatehouse.Rung` (the struct and its resolve from `rungs:` over the preset's declarations), give the preset the four declarations of design D7, register the `rungs:` section with the settings schema, and replace each name branch in `lib/gatehouse/gates.ex` (`:658`, `:803`, `:948`, `:995-1001`, `:1483`) by the field D7 names; add a source test that fails on a `gate ==` or `gate in` match in that file. Verify S1 to S4 and `gates_tree_pass_test.exs`, `gates_base_refresh_test.exs` and `gates_cheap_stage_test.exs` unchanged. Fault-injection plan: keep the `gate == :prepush` guard on the base refresh; S2 still passes but a rung `push_main` with `refresh_base: true` never refreshes, so the source test and S1's twin for `prepush` fail. Oracle: an implementation that maps names to properties inside `Gatehouse.Gates` passes S2 and S4 and fails S1, whose rung `commit` has no name entry. {after: none} {tokens: 120000} {tier: standard}
- [ ] 8.2 Write the Lagrange twin of `gates/FR-052/S3` first in `ops/test/gates_rung_context_test.exs`; red while `ops/lib/gates.ex:120` sets `LAGRANGE_PREPUSH`. Then make each Lagrange step that read the variable read `context.rung.name`, delete the `System.put_env` in `wrap/2` and `LAGRANGE_PREPUSH` from the `@unset` list in `ops/lib/canary.ex:30`, and rewrite `ops/test/loop_rehearsal_scope_test.exs:91` to drive the rung through the context. Verify S3 and `mix test ops/test/loop_rehearsal_scope_test.exs`. Fault-injection plan: keep the `put_env` beside the context; S3 fails on the variable in the step's environment. Oracle: a step that reads both the context and the variable passes the print and fails the environment clause. {after: 8.1} {tokens: 60000} {tier: standard}
- [ ] 8.3 Write `gates/FR-053/S1` to `S4` first in `packages/gatehouse/test/gatehouse/githooks_pre_push_rung_test.exs`; red while `priv/githooks/pre-push:13` matches `main | master` and `:35-36` runs `mix openspec.check`. Then validate `push:` in `Gatehouse.Rung` (one rung per value), derive `githooks.push.trunk_gate` and `githooks.push.branch_task` from the rungs in the resolved settings that `install-git-hooks-from-gatehouse-only` writes for the hooks, make the branch push run `mix gatehouse.run <rung>` with the merge base as its diff base, and add the hand-set value finding and S4 to `Gatehouse.Ladder.Check`. Verify S1 to S4 and `gates/FR-047/S1`. Fault-injection plan: leave the default `branch_task` at `gatehouse.openspec.check`; S3 runs the wrong task and fails. Oracle: a hook that reads `base:` but still runs `mix openspec.check` passes S1's trunk half and S2, and fails S1's branch half and S3. {after: 8.1} {tokens: 90000} {tier: standard}
- [ ] 8.4 Write `gates/FR-054/S1` to `S3` first in `packages/gatehouse/test/gatehouse/ladder_docs_test.exs`; red while `Gatehouse.Table` renders steps only and no check reads the docs. Then render the rung section in `Gatehouse.Table` from `Gatehouse.Rung`, add the docs finding to `Gatehouse.Ladder.Check` by design D9, and replace the tier table in Lagrange's `docs/agents/gates.md` (`:3-15`) with the why and a pointer to `mix gatehouse.brief --gates`. Verify S1 to S3 and `mix gatehouse.ladder --check` on Lagrange. Fault-injection plan: render the rung table from the preset instead of the resolved rungs; S1 fails on the `land` seat. Oracle: a table rendered from the preset passes S2 and S3 and fails S1. {after: 8.1} {tokens: 70000} {tier: standard}
- [ ] 8.5 Write `gates/FR-055/S1` to `S3` first in `packages/gatehouse/test/gatehouse/preflight/archives_test.exs`; red while `Gatehouse.Preflight.checks/2` holds no archive check. Then add `Gatehouse.Preflight.Archives` by design D10, register `preflight: [archives:]` with the settings schema, add the CI script finding to `Gatehouse.Ladder.Check`, set `preflight: [archives: [phx_new: <the pinned requirement>]]` in Lagrange's `.gatehouse.exs`, and delete the `mix archive.install hex phx_new --force` line from `.gitlab-ci.yml:22`. Verify S1 to S3 and `gate_preflight_test.exs` unchanged. Fault-injection plan: drop the CI script finding; S3 fails. Oracle: an archive check without the CI finding passes S1 and S2 and fails S3. {after: 8.1} {tokens: 60000} {tier: standard}
- [ ] 8.6 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate give-every-repository-one-gate-ladder-and-lane-worker --strict`; verify each exits 0 and that `mix gatehouse.ladder --check` on Lagrange reports no rung, push, docs or archive finding. {after: 8.2, 8.3, 8.4, 8.5} {tokens: 20000} {no-behavior: gate runs; no logic} {tier: standard}
