## 1. Tiers make the exports

- [ ] 1.1 Write `packages/lagrange_resource/test/lagrange/boundary_test.exs` first for `platform/FR-144/S1` and `S2`, with two fixture packages compiled in a tmp dir. It is red until `Lagrange.Boundary` exists. Verify the S1 failure names both modules. Oracle: exporting every module passes S2 and fails S1, so S1 asserts the refusal.
- [ ] 1.2 Write `Lagrange.Boundary` by D1 and switch `lagrange_host`, `live_optimistic` and `gatehouse` to it. Verify 1.1 and `mix compile --warnings-as-errors` in each.
- [ ] 1.3 Convert the remaining packages in D2 order, one commit each, removing each opt-out row as its files go. Verify `mix precommit` after each package. Fault-injection: re-add an opt-out in one file and see 1.4 fail.
- [ ] 1.4 Write `ops/test/surface_step_test.exs` for `platform/FR-144/S3`, then add the opt-out text check to the surface step. Verify it names the file.

## 2. Baselines shrink

- [ ] 2.1 Write `packages/gatehouse/test/gatehouse/package_surface/classes_test.exs` for `platform/FR-145/S1` and `S2` first. Verify red on `main`, where S1 needs an `own-package` row.
- [ ] 2.2 Drop the `own-package` and `product` classes from the surface writer, rewrite every `surface.baseline`, and delete the exports from `ops/contexts.exs`. Verify 2.1 and that the rows fall to 700 or fewer; record the count as `MEASURED`.

## 3. Packages that publish nothing

- [ ] 3.1 Write `ops/test/published_entry_points_test.exs` for `platform/FR-146/S1` and `S2` first. Verify S1 fails on `main`.
- [ ] 3.2 Tag the modules Axonn, Reelsberry and the product template name in `lagrange_host` and `live_optimistic`, and regenerate their snapshots. Verify 3.1.
  Deferred: after remove-confusing-names, which renames `lagrange_host` to `lagrange_deploy`; tag `LagrangeDeploy` then.

## 4. One step

- [ ] 4.1 Replace `boundary.packages`, `package_surface` and `registries` in `ops/lib/gates.ex` with one `surface` step by D4, keeping `layers` its own step. Verify `mix precommit` lists one step where three ran and that each of 1.4, 2.1 and 3.1 still fails through it.
- [ ] 4.2 Run `mix precommit`, `mix openspec.check` and `openspec validate declare-the-public-surface-in-one-place --strict`.
