## 1. The rungs

- [ ] 1.1 Write `gates/FR-014/S1` to `S3` first in `packages/gatehouse/test/gatehouse/ladder_test.exs` over fixture repositories; red on `main`, which has no `land` or `nightly` gate. Then add `rungs:` to steps, `land` and `nightly` gate names in `gatehouse.run`, the preset's assignment, and `Gatehouse.Ladder` with `mix gatehouse.ladder` by design D1. Verify S1 to S3. Oracle: S2's precommit table omits `a`; a runner that ignores `rungs:` lists `a` in precommit and fails S2.
  Fault-injection: `rungs:` is ignored and every step runs in every rung, and then the rungs print in alphabetical order.
  Caught-by: `packages/gatehouse/test/gatehouse/ladder_test.exs`.
- [ ] 1.2 Add the `land` and `nightly` aliases to Lagrange's `mix.exs`, assign each step of `Ops.Gates` to its rungs, and replace the tiers table of `docs/agents/gates.md` with the ladder's. Verify `mix gatehouse.ladder` prints four rungs and `mix gates.check` exits 0.
  {no-behavior: configuration and docs over the runner tested in 1.1}

## 2. Scope per rung

- [ ] 2.1 Write `gates/FR-007/S1` to `S3` first in `packages/gatehouse/test/gatehouse/ladder_scope_test.exs`; red until `land` records its verdict and `nightly` writes its rows. Then record `land`'s verdict under the tree hash in the record of `testing/FR-1033` by design D2, make `nightly` read the note of `gates/FR-010` for its keyless suite, and write `nightly` rows under its own gate name. Verify S1 to S3. Oracle: S2 passes with no test run and names `land`; recording the verdict under the head sha instead of the tree hash misses a rebased head with the same tree and fails S2.
  Fault-injection: the verdict is keyed by commit sha, and then `nightly` rows are written under `prepush`.
  Caught-by: `packages/gatehouse/test/gatehouse/ladder_scope_test.exs`.

## 3. Budgets

- [ ] 3.1 Write `gates/FR-008/S1` and `S2` first in `packages/gatehouse/test/gatehouse/ladder_test.exs`; red on `main`, which writes no `total` row. Then add the `total` row in `Gatehouse.Catches` by design D3 and the over-budget warning. Verify S1 and S2. Oracle: S2 exits 0 and names the three slowest steps in order; summing step seconds instead of wall time reports 2.4 s for a 1.1 s run and fails S1's equality with the measured wall time within 0.2 s.
  Fault-injection: the total row records the sum of step seconds, and then the slowest steps are listed in run order.
  Caught-by: `packages/gatehouse/test/gatehouse/ladder_test.exs`.
- [ ] 3.2 Write `gates/FR-008/S3` and `S4` first in the same file; red until `--write` exists. Then add `mix gatehouse.ladder --write` by design D4. Verify S3 and S4. Oracle: S4's row is unchanged byte for byte; a writer that sets the row to the p90 unconditionally raises it to 610 and fails S4.
  Fault-injection: `--write` sets the row to the p90 whatever its direction, and then failed runs count toward the p90.
  Caught-by: `packages/gatehouse/test/gatehouse/ladder_test.exs`.
- [ ] 3.3 Seed `ops/baselines/ladder.tsv` from Lagrange's ledger once 20 passing `total` rows exist for each rung, or at the proposal's Q2 targets until then, each with its `MEASURED` comment, and record the measurement in `docs/agents/measurements.md`. Verify `mix gatehouse.ladder --check` reports no budget finding.
  {no-behavior: seed data for the ratchet tested in 3.2}

## 4. Conformance

- [ ] 4.1 Write `gates/FR-009/S1` to `S3` first in `packages/gatehouse/test/gatehouse/ladder_check_test.exs` over a conforming fixture and a RESHER-shaped fixture; red on `main`. Then add `mix gatehouse.ladder --check` and run it in Lagrange's `prepush`. Verify S1 to S3. Oracle: S2 names five findings and S1 none; a hook check that only tests the hook file exists passes S2's missing `pre-push` hook only by accident and fails the S1 variant whose hook runs `mix test`.
  Fault-injection: the hook check tests only that the file exists, and then a `prepush` alias holding `test` is not reported.
  Caught-by: `packages/gatehouse/test/gatehouse/ladder_check_test.exs`.
- [ ] 4.2 Write `gates/FR-009/S4` first in `packages/gatehouse/test/gatehouse/ladder_check_test.exs`; red until the canary runs the check. Then make the canary step run `mix gatehouse.ladder --check` in each product and report findings as `warned`. Verify S4. Oracle: the run exits 0 with the canary `warned`; a canary that propagates the product's exit status fails the run and fails S4.
  Fault-injection: the canary passes the product's exit status through.
  Caught-by: `packages/gatehouse/test/gatehouse/ladder_check_test.exs`.

## 5. The lane worker

- [ ] 5.1 Write `coding-loop/FR-161/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_worker_test.exs`; red on `main`, which has no template. Then add `priv/claude_plugin/agents/lane-worker.md.eex` and render it in `SkillsInstall` by design D5, reading `readonly:`, `text:`, `commits: [trailers:]` and `lane_worker: [never_open:, notes:]`. Verify S1 to S3. Oracle: S2's file has neither section and S1's has both; a render that prints empty headings for unset keys fails S2.
  Fault-injection: unset keys render empty sections, and then the trailer is read from `git config` instead of settings.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_worker_test.exs`.
- [ ] 5.2 Write `coding-loop/FR-162/S1` and `S2` first in the same file; red until the install compares a fresh render. Then compare against a fresh render in `--check` and add the finding to `mix gatehouse.ladder --check`. Verify S1 and S2 and `coding-loop/FR-129/S1`. Oracle: S1 reports staleness and S2 keeps the hand line; comparing only against the recorded hash misses S1 and fails it.
  Fault-injection: `--check` compares with the recorded content only, and then a hand-edited file is overwritten.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_worker_test.exs`.
- [ ] 5.3 {person: add to `.gatehouse.exs` `commits: [trailers:]` with the trailer lane briefs name today and `lane_worker: [never_open:]` with the paths they forbid, as design D5 reads them} Then run `mix gatehouse.openspec.skills --agents claude` on Lagrange; verify `.claude/agents/lane-worker.md` names the trailer and `mix gatehouse.ladder --check` reports no lane-worker finding.
  {no-behavior: settings a person adds to a read-only file; the render is tested in 5.1}

## 6. The brief

- [ ] 6.1 Write `coding-loop/FR-163/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_brief_test.exs`; red on `main`, whose lane reference names no `lane-worker`. Then rewrite `lagrange-orchestrator/references/lanes.md` to start lanes as `lane-worker` with the brief's fields only, by design D6. Verify S1 and S2 and the `prompt_names` step. Oracle: S2 fails naming the added line; a check that reads the whole file instead of the brief's field list flags the reference's own pointer to the protocol and fails S1.
  Fault-injection: the marker search runs over the whole file, and then the trailer marker is left out of the list.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_brief_test.exs`.

## 7. Gates

- [ ] 7.1 Confirm `gates/FR-007` to `FR-009`, `gates/FR-014`, and `coding-loop/FR-161` to `FR-163` are still this change's (`mix gatehouse.openspec.id_next <capability> --peek` and the reservation file), renumbering if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate give-every-repository-one-gate-ladder-and-lane-worker --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
