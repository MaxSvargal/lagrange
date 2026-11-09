## 1. Preset

- [x] 1.1 Add `Gatehouse.Steps.preset/2` and the `preset:` and `skip:` reading in the gates config (design D1). Verify `testing/FR-1132/S1` and `S2`. Oracle: a skip without a reason is accepted.
  Done: `packages/gatehouse/test/gatehouse/preset_test.exs` passes S1 and S2.
- [x] 1.2 Move `shellcheck` into `Gatehouse.Steps`, and have Lagrange's `ops/lib/gates.ex` call it. Verify `testing/FR-1133/S1`. Oracle: the step passes with no shellcheck on `PATH`.
  Done: `Gatehouse.Shellcheck`; `ops/scripts/shellcheck.sh` deleted; `shellcheck_step_test.exs` passes S1 and the no-binary case.

## 2. Planner

- [x] 2.1 Add `Gatehouse.Planner.Diff` from `Ops.DiffScope`'s generic rows, and have `Ops.DiffScope` delegate to it. Verify `testing/FR-1134/S1` and Lagrange's existing diff-scope tests. Oracle: `Planner.Whole` runs `shellcheck` on S1's change.
  Done: `planner/diff_test.exs` and `ops/test/diff_scope_test.exs` pass; a `.shellcheckrc` now runs shellcheck whole in place of the deleted script.

## 3. Lanes

- [x] 3.1 Make `LagrangeTestKit.Tiers.all/0` public, with the tier file read from `.gatehouse.exs`. Add `LagrangeTestKit.Lanes` and replace `Ops.TierLanes`. Verify `testing/FR-1135/S1`. Oracle: the hard-coded `ops/tiers.exs` misses a fixture's `test/tiers.exs`.
  Done: `lagrange_test_kit/test/lagrange_test_kit/lanes_test.exs` passes S1; `ops/lib/tier_lanes.ex` deleted, ops tier tests pass from `ops/`, which now depends on the kit.

## 4. Rules

- [ ] 4.1 Classify each Axonn rule module and check (design D5) by reading it. Move the framework-usage ones into `lagrange_test_kit` and the generic ones into gatehouse, each with its tests and its paths in `.gatehouse.exs`. Record any that check product concepts as staying. Verify `testing/FR-1136/S1` per moved rule. Oracle: each moved rule's own negative fixture fails it.
- [ ] 4.2 Add the no-product-name test for the shipped rules. Verify `testing/FR-1136/S2`. Oracle: adding `apps/axonn` to a fixture rule fails it.

## 5. Install

- [x] 5.1 Enable the plugin in `mix gatehouse.install` (design D6). Verify `testing/FR-1137/S1`. Oracle: without the edit, `hooks.check` lists no plugin hooks.
  Done: `gatehouse_install_test.exs` passes S1; it reads the plugin's Bash hooks from its `hooks.json`, since gatehouse's suite cannot load `HooksCheck`.

## 6. Gates

- [ ] 6.1 Lagrange's `.gatehouse.exs` takes the preset. `mix precommit`, `mix prepush` and `mix openspec.check` are green, with the gatehouse and test-kit suites.

## 7. Products (after the pin)

- [ ] 7.1 Axonn switches to `preset: :product`, with a skip and reason for each red step. It deletes the forks proposal.md lists, runs `mix gatehouse.install`, and deletes `ops/scripts/bookkeeping_merge.exs` and its stale `.githooks`. Verify that `mix precommit` is green and that `mix gatehouse.brief --gates` lists the preset.
