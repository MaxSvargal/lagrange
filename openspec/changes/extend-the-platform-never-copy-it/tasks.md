## 0. Person step

- [ ] 0.1 The person applies `person/001-principle-xiii-extend-never-copy.patch` with `git apply` and commits it alone with `Approved-By: person`, naming the owner's 2026-11-15 answer and standing permission 13. Verify `git grep -n "Extend, never copy" packages/gatehouse_openspec/priv/openspec/principles.md` prints rule 8, and `mix gatehouse.openspec.check` passes. {tokens: 5000}

## 1. Merge order

- [x] 1.1 Write `platform/FR-266/S1` to `S3` first in `packages/lagrange_resource/test/lagrange/extension/points_test.exs`. They stay red while no function gathers the layers. Then add `Lagrange.Extension.Points.gather/3` (design D5, D6), with `:append`, `:merge` and `:single`, validation of each contribution, and a refusal naming the point, contributor, field and expected shape. Verify S1 to S3, and property-test that every `:append` result keeps each layer's entries in order. {tokens: 40000}
  Fault-injection: packages/lagrange_resource/lib/lagrange/extension/points.ex -- let a later layer's list replace the earlier ones
  Caught-by: packages/lagrange_resource/test/lagrange/extension/points_test.exs -- a host's packages add to the platform's

## 2. Declare the points

- [x] 2.1 Write `platform/FR-265/S1` to `S3` first in `packages/gatehouse/test/gatehouse/extension_points_test.exs`, against fixture modules. Then extend `Gatehouse.Graph.References` to read `extension_point:` doc metadata, and add the declaration check to the `surface` step. Verify S1 to S3, and that a package with no points passes unchanged. {tokens: 40000}
  Fault-injection: packages/gatehouse/lib/gatehouse/extension_points.ex -- skip the `contract_test` field when checking a point
  Caught-by: packages/gatehouse/test/gatehouse/extension_points_test.exs -- a point with no contract test is refused
- [x] 2.2 Add `extension_point:` metadata to every existing point: the `Lagrange.Extension` callbacks, the `LagrangeHost.Playbook` manifest keys, the tenant lifecycle participants and the `.gatehouse.exs` settings a product fills. Each cites the requirement that states it. Where that requirement lacks the standard's parts, write an SCR from `packages/gatehouse_openspec/priv/openspec/templates/scr.md`; never edit the spec. Verify the declaration check passes on the whole tree. {tokens: 60000}

## 3. Contract tests

- [x] 3.1 Write `platform/FR-267/S1` first in `packages/lagrange_test_kit/test/lagrange_test_kit/extension_point_case_test.exs`. Then add `Lagrange.TestKit.ExtensionPointCase`, which takes a point and a contribution and asserts that the contribution validates, sits in its place and takes effect. Ship one case per point from 2.2 in the owning package's test kit, and run each against a fixture contribution in that package's suite. Verify S1. {tokens: 60000}
  Fault-injection: packages/lagrange_test_kit/lib/lagrange/test_kit/extension_point_case.ex -- assert validation only, not that the contribution is in effect
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/extension_point_case_test.exs -- a product proves its contribution
- [x] 3.2 Write `platform/FR-267/S2` in `extension_points_test.exs`. Then make the declaration check report a product contribution whose point's case no product test uses. Verify S2. {tokens: 25000}
  Fault-injection: packages/gatehouse/lib/gatehouse/extension_points.ex -- count any test file that names the point as a use of its case
  Caught-by: packages/gatehouse/test/gatehouse/extension_points_test.exs -- a contribution with no contract test is reported

## 4. Catalog

- [x] 4.1 Write `platform/FR-268/S1` and `S2` first in `packages/gatehouse/test/mix/tasks/gatehouse_tier_points_test.exs`. Then add `--points`, `--json` and `--search` to `mix gatehouse.tier` (design D7), printing the contract version first. Verify S1, S2 and that `--surface` prints as before. {tokens: 30000}
  Fault-injection: packages/gatehouse/lib/gatehouse/tier.ex -- read the points from the first package only
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_tier_points_test.exs -- the catalog is read from code
- [ ] 4.2 Write `platform/FR-268/S3` in `packages/gatehouse_openspec/test/gatehouse/open_spec/skills_name_the_catalog_test.exs`. Then add the catalog step to `lagrange-lane-protocol` and `lagrange-orchestrator`, before product code is written. Verify S3 and that `prompt_names` passes. {tokens: 15000}

## 5. Copies and lifecycle

- [ ] 5.1 Write `platform/FR-264/S1` to `S3` first in `packages/gatehouse/test/gatehouse/copies_test.exs`, with fixture products copying, squatting and calling. Then add the copies check (design D3) to the product's precommit step that reads tiers. Each finding names the copy, the original and `mix gatehouse.tier --points`. Verify S1 to S3. {tokens: 60000}
  Fault-injection: packages/gatehouse/lib/gatehouse/copies.ex -- compare fingerprints without renaming variables by position
  Caught-by: packages/gatehouse/test/gatehouse/copies_test.exs -- a copied platform module is a finding
- [ ] 5.2 Write `platform/FR-264/S4` and `S5` first in `packages/gatehouse/test/gatehouse/copies_exemptions_test.exs`. Then read exemption rows through the FR-1282 ledger, or a keyed `Gatehouse.Bookkeeping` file until it lands (design D4). Verify S4 and S5. {tokens: 30000}
  Fault-injection: packages/gatehouse/lib/gatehouse/copies.ex -- accept a row the base does not hold
  Caught-by: packages/gatehouse/test/gatehouse/copies_exemptions_test.exs -- a new copy cannot be exempted on the branch that adds it
- [ ] 5.3 Write `platform/FR-269/S1`, `S3` and `S4` first in `packages/gatehouse/test/gatehouse/extension_contract_version_test.exs`, and `S2` in `packages/lagrange_resource/test/lagrange/extension/deprecated_point_test.exs`. Then add the contract version to `Lagrange.Extension`, the version, shim and `Affects:` checks next to `Gatehouse.Deprecations`, the shim warning in `gather/3`, and the list of changed points in `mix lagrange.upgrade`. Verify S1 to S4. {tokens: 50000}
  Fault-injection: packages/gatehouse/lib/gatehouse/extension_points.ex -- accept a removal task whatever change holds it
  Caught-by: packages/gatehouse/test/gatehouse/extension_contract_version_test.exs -- a shim with no removal task is refused

## 6. Follow-ups (not implemented here)

Each follow-up is its own change, or a task of the change named in design's "Known copies". Every one declares its point by `platform/FR-265` and ships its case by `platform/FR-267`.

- [ ] 6.1 Loop host extra apt packages: make `lagrange_base_extra_packages` an `:append` playbook point, and stop `@loop_vars` from replacing the product's and the host's entries. New change. {tokens: 40000}
- [ ] 6.2 RESHER's approve, readonly, files, loop_gates, loop_lane and tenant_isolation: once the changes listed in design's "Known copies" land, RESHER deletes each copy and moves to the platform point. Until then each copy is an exemption row with an end date. RESHER changes, one per copy. {tokens: 10000}
- [ ] 6.3 ui_reachability: a product check registered through a pack (`verification/FR-1286`). New change after `rebuild-the-gates-on-one-check-kernel`. {tokens: 10000}
- [ ] 6.4 `Gatehouse.Text` forbid_chars: an `:append` settings point for a product's forbidden characters. New change. {tokens: 10000}
- [ ] 6.5 Comments: an `:append` point for a product's comment rules. New change. {tokens: 10000}
- [ ] 6.6 Migrations second step: a point in `mix lagrange.migrations.check` for a product's second migration step. New change. {tokens: 10000}
- [ ] 6.7 The protected-paths hook, Ash builder calls in `beam_calls`, test DB owner and app roles, and SourceRules rules: confirm that each covering change (design, "Known copies") declares its point by this standard, or write an SCR on it. {tokens: 15000}

## 7. Gates

- [ ] 7.1 Run `mix precommit`, `openspec validate extend-the-platform-never-copy-it --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. {tokens: 15000}
