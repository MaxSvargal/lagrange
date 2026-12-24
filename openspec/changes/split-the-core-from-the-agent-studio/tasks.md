## 1. Measure and list

- [ ] 1.1 Write `packages/lagrange_web_kit/test/lagrange_web/core_only_fixture_test.exs` first: it builds a fixture product that lists only `lagrange_web_kit` and asserts `platform/FR-142/S1`. It is red on `main` because the build holds `Lagrange.Engine` beams. Record the closure (143,722 lines) and the fixture's compile time as `MEASURED` in `docs/agents/measurements.md`. Verify the test fails for that reason only. {tier: standard}
- [ ] 1.2 Print the move list by D2 from `Gatehouse.Graph` references: each web_kit, admin_kit and test_kit_web module and each `priv` file the placement table moves, with its consumers, destination (Axonn's repository or `lagrange_engine_admin`), line count and, for a module that stays, its reason (`second-consumer`, `core`). Add no hosting row: by D7 the package stays and is not on the list (SCR-001). Commit it as `ops/moved.tsv`. Verify that every one of the 15 engine-naming shell files is on it, that `Shell.Router` and `Shell.CapabilityTier` are not, that no `lagrange_engine` module is, and that every row of the placement table in design.md agrees with the list; correct the table where it does not.
- [ ] 1.3 Write the REMOVED deltas of D4b into this change: for each capability, each requirement whose holding tests in `openspec/specs/obligations.lock` all move to Axonn. Verify `openspec validate split-the-core-from-the-agent-studio --strict` and that no REMOVED requirement keeps a holding test on the stay side.
  Includes `web-shell/FR-412` once `host-clean-by-construction` task 1.3 has landed its test beside `run_feed.ex` (that change's D7); if it has not, the move waits for it or that change's SCR moves FR-412 to Axonn's tree first.

## 2. Inside Lagrange

- [ ] 2.1 Write `test/gates/moved_test.exs` first for `platform/FR-143/S1` and `S2`, then the check over `ops/moved.tsv`. Verify both pass and a fixture web_kit file defining a listed module fails naming the file, the module and Axonn. Oracle: a check that reads module names without the destination column passes S1's failure but names no product, so S1 asserts the product. {tier: standard}
- [ ] 2.2 Make `lagrange_billing` and `lagrange_storage` optional in the web kit by D3. Verify `platform/FR-142/S2`. Oracle: guarding the controller but not its route passes the compile and fails the request with a missing module, so S2 requests the route.
- [ ] 2.3 Write the fixture-product test for `admin-console/FR-063/S1` and `S2` first. Create `packages/lagrange_engine_admin` by D4a with its layer in `ops/layers.exs` and a `contexts.exs` entry, move the agent pages and `atlas_live/` with `AtlasLive.Feed` into it as `LagrangeEngineAdmin.*`, register the pages through the admin kit's page declaration (D5), return the feed from its extension's children, and drop the admin kit's runtime engine edge. Verify `admin-console/FR-063`, the admin kit's suite, and that the admin kit names no `Lagrange.Engine` module. {tier: standard}
- [ ] 2.4 Remove the Russian example sentences from `packages/lagrange_engine/lib/lagrange/engine/prompt/shipped/reader.progress.md` by D6a, keeping its English examples. Verify the engine's prompt tests and that no file under `packages/lagrange_engine/lib` holds Cyrillic.
  Superseded: `ship-russian-translations-as-a-locale-package` (its D4, tasks 1.2 and 3.1) turns these sentences into translation data instead of deleting them, and this change does not edit the template (D6a). A person drops this task; an agent may not rewrite it (`verification/FR-1004`).
- [ ] 2.5 Add one upgrader step by D4 listing every moved name from `ops/moved.tsv` and its new name (`AxonnStudio.*` for the chat studio by default, `LagrangeEngineAdmin.*` for the agent pages), the `AtlasLive.Feed` child included. Verify the step's dry run on a fixture product that names a sample of each.

## 3. Move into Axonn's repository (permitted by the owner on 2026-11-05)

The owner permitted, on 2026-11-05, the move of the parts the placement
table sends to Axonn into Axonn's repository. The permission covers
those parts only: the agent engine, `lagrange_engine_admin` and
`lagrange_hosting` stay in Lagrange, and any other edit in Axonn,
Reelsberry or RESHER still needs its own permission.

- [ ] 3.1 Create the package in Axonn's repository by D1 as a path dependency; move the chat studio modules, their journeys and the `studio` messages only they use (D6a) by `ops/moved.tsv`; run the upgrader step of 2.5 on Axonn, which also points Axonn at `lagrange_engine_admin`; delete the moved files from Lagrange and drop the runtime engine edges of `lagrange_web_kit` and `lagrange_test_kit_web`, in paired commits. Verify 1.1 passes, `platform/FR-143`, and `mix prepush` in Lagrange and in Axonn. Axonn's production deploy waits for its owner.
- [ ] 3.2 Record the after numbers: closure lines, engine dependents, single-consumer `lib` lines left in Lagrange and fixture compile time, as `MEASURED` rows. Verify the closure is 60,000 lines or fewer and the engine dependents are `hosting`, `model_access`, `observability` and `engine_admin`.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate split-the-core-from-the-agent-studio --strict`.
