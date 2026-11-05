## 1. Measure and list

- [ ] 1.1 Write `packages/lagrange_web_kit/test/lagrange_web/core_only_fixture_test.exs` first: it builds a fixture product that lists only `lagrange_web_kit` and asserts `platform/FR-142/S1`. It is red on `main` because the build holds `Lagrange.Engine` beams. Record the closure (143,722 lines) and the fixture's compile time as `MEASURED` in `docs/agents/measurements.md`. Verify the test fails for that reason only.
- [ ] 1.2 Print the D2 move list from `Gatehouse.Graph` references: each web_kit and admin_kit module that names `Lagrange.Engine`, `Lagrange.Billing` or `Lagrange.Storage`, or is named only by such modules. Save it in this change as `moves.tsv` and verify that every one of the 15 engine-naming shell files is on it and `Shell.Router` is not.

## 2. Move

- [ ] 2.1 Create `packages/lagrange_studio` with `mix.exs`, a layer above the core in `ops/layers.exs` and a `contexts.exs` entry, and write `test/gates/studio_layer_test.exs` first for `platform/FR-143/S1` and `S2`. Verify both pass and a fixture web_kit file naming `LagrangeStudio.X` fails the `layers` gate. Oracle: placing the studio at the web kit's rank passes S2 and fails S1 silently, so S1 asserts the failure names the file.
- [ ] 2.2 Move the listed shell modules to `LagrangeStudio.*` with their tests and journeys, and add one upgrader step listing every old and new name. Verify `mix test` in both packages and the upgrader's dry run on a copy of Axonn naming each moved name.
- [ ] 2.3 Write the studio's fixture-product test for `studio/FR-001/S1` and `S2` first. Move the agent pages and `atlas_live/` with `AtlasLive.Feed` from `lagrange_admin_kit/lib/lagrange_admin_web/live/` to the studio, add the feed's rename to the upgrader step, and register the pages through the admin kit's page declaration. Verify `studio/FR-001`. Verify the admin kit's suite and the studio's page tests, and that the admin kit no longer names `Lagrange.Engine.Roles` or `Lagrange.Engine.Profiles`.
- [ ] 2.4 Make `lagrange_billing` and `lagrange_storage` optional in the web kit by D3 and drop the runtime engine edges of `lagrange_web_kit` and `lagrange_test_kit_web`. Verify 1.1 passes, and `platform/FR-142/S2`. Oracle: guarding the controller but not its route passes S1's compile and fails its request with a missing module, so S1 requests the sign-in page.

## 3. Products

- [ ] 3.1 Take the pin in Reelsberry, then Axonn, through the upgrader. Verify `mix prepush` in each. Axonn's production deploy waits for its owner.
- [ ] 3.2 Record the after numbers: closure lines, engine dependents and fixture compile time, as `MEASURED` rows. Verify the closure is 60,000 lines or fewer.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate split-the-core-from-the-agent-studio --strict`.
