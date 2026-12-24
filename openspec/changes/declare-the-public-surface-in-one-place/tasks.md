## 1. Tiers make the exports

- [x] 1.1 Write `packages/lagrange_resource/test/lagrange/boundary_test.exs` first for `platform/FR-144/S1` and `S2`, with two fixture packages compiled in a tmp dir. It is red until `Lagrange.Boundary` exists. Verify the S1 failure names both modules. Oracle: exporting every module passes S2 and fails S1, so S1 asserts the refusal.
  Built as: a `scratch_web` package calls `ScratchCore.Ledger` of a `scratch_core` package; a third, `boundary_kit`, holds a copy of `lib/lagrange/boundary.ex`, as `lagrange_resource` holds it for the real packages. S1 asserts the `--warnings-as-errors` compile fails naming `ScratchCore.Ledger` and `lib/scratch_web/page.ex`; S2 retags the ledger public and asserts the compile passes. S2 checks the compile only: the `surface` step it also names is task 4.1.
  Not run: the lane brief (no-check mode) forbids running tests; the orchestrator runs them.
  Fault-injection: `packages/lagrange_boundary/lib/lagrange/boundary.ex` -- `exports/2` exports every module of the boundary, the task's oracle; not run in the lane (no-check).
  Caught-by: `packages/lagrange_boundary/test/lagrange/boundary_test.exs`:114 -- "a web kit naming an internal kernel module fails to compile, naming both".
- [x] 1.2 Write `Lagrange.Boundary` by D1 and switch `lagrange_host`, `live_optimistic` and `gatehouse` to it. Verify 1.1 and `mix compile --warnings-as-errors` in each.
  Partly built: `packages/lagrange_boundary/lib/lagrange/boundary.ex`, in a package of its own that depends on `boundary` alone, with its `api.snapshot` row, changelog line, `ops/layers.exs` row and the 1.1 test moved with it (now on ExUnit's `:tmp_dir`, since a test dependency on `gatehouse` would cycle once gatehouse uses the package). A module belongs to the boundary that is its longest prefix among the boundaries the package's `lib` declares (`use Boundary`, `Lagrange.Boundary` or `Lagrange.Domain`, not `classify_to:`), so a sub-boundary's module is not exported by its parent. Its own boundary keeps `check: [in: true]`, so the opt-out count does not rise; a caller in `lagrange_resource` itself would have to list it in `deps:`.
  Decided (orchestrator, standing item 13, 2026-12-03): Q1 (a). No package qualifies as a common home: `lagrange_host` and `live_optimistic` reach `gatehouse` only in `:test`, and the macro runs in every env, so the wrapper moved from `lagrange_resource` to the new `packages/lagrange_boundary`. Q2: yes; the orchestrator makes the person commit at landing. The exact edit, `.gatehouse.exs` line 126:
  `    uses: ["Boundary", "Lagrange.Boundary", "Lagrange.Domain"],` in place of `    uses: ["Boundary", "Lagrange.Domain"],`.
  Switched: `lagrange_host`, `live_optimistic` and `gatehouse` each depend on `{:lagrange_boundary, path: "../lagrange_boundary", runtime: false}` and declare their package boundary with `use Lagrange.Boundary` (Mix tasks keep `use Boundary, classify_to:`); `live_optimistic` and `gatehouse` keep their opt-out until 1.3. `lagrange_boundary` runs the boundary compiler (`verification/FR-090`) and has its `usage-rules.md`, `surface.baseline`, `options.ceiling` and `test.ceiling`.
  Not run: the 1.1 test and the three compiles (no-check lane); the orchestrator runs them.
  Fault-injection: `packages/lagrange_boundary/lib/lagrange/boundary.ex` -- `exports/2` ignores the `tier:` tag, so a public module is not exported; not run in the lane (no-check).
  Caught-by: `packages/lagrange_boundary/test/lagrange/boundary_test.exs`:130 -- "tagging the kernel module public is the only edit that publishes it".
- [ ] 1.3 Convert the remaining packages in D2 order, one commit each, removing each opt-out row as its files go. Verify `mix precommit` after each package. Fault-injection: re-add an opt-out in one file and see 1.4 fail.
  reopened: 3758 not-exported calls remain; declare the exports before dropping the opt-outs
  Done, one commit per package, each package's opt-out row removed or lowered as its files went: `live_optimistic`, `gatehouse`, `gatehouse_openspec`, `lagrange_ai`, `lagrange_app`, `lagrange_browser`, `lagrange_canvas`, `lagrange_gen`, `lagrange_payments`, `lagrange_test_kit`, `lagrange_observability`, `lagrange_site` (`LagrangeFonts` lists `LagrangeSite` in `deps:` for the public `LagrangeSite.Fetch`), the `Lagrange.Billing` domain, then `lagrange_admin_kit`, `lagrange_hosting`, `lagrange_engine`, `lagrange_model_access`, `lagrange_storage`, `lagrange_resource`, `lagrange_kernel`, `Lagrange.Billing.Extension` and the test-support fixtures of `lagrange_test_kit`, `lagrange_test_kit_web` and `lagrange_web_kit`. `Lagrange.Domain` hands `boundary:` to `use Lagrange.Boundary`, so a checked domain exports by tier. `Lagrange.Boundary` skips modules defined under an `if Code.ensure_loaded?(...)` whose dependency is absent, so an optional module is not an unknown export.
  No `check: [in: false` or `out: false` is left in any package; `ops/baselines/boundary_opt_outs.tsv` holds its header alone. `deps:` were written from the calls between each package's boundaries, read from the sources. A cycle Boundary would refuse is broken by a `dirty_xrefs:` entry on the side with fewer calls (for example `Lagrange.Storage.Repository` to `Filesystem`, `Lagrange.Tracing` to `Lagrange.Engine.Clock`, the kernel's `Accounts`, `Operators`, `Migrations` and `RLS` to `Lagrange.Platform.Release`), and an untagged module another boundary of the same package calls is a dirty xref rather than a new export. `lagrange_admin_kit` keeps two boundaries: `LagrangeAdminWeb` names `LagrangeAdminKit.Router` only as route data, so there is no cycle, and the three modules the router macro expands to are `tier: :extension`. Each commit body lists its edges.
  Not run: the package compiles and `mix precommit` (no-check lane); the orchestrator runs them. Calls made inside Ash and Spark DSLs or built at macro runtime are not in the source read, so a compile may name a missing dep. The fault injection is in 1.4.
- [x] 1.4 Write `ops/test/surface_step_test.exs` for `platform/FR-144/S3`, then add the opt-out text check to the surface step. Verify it names the file.
  Built as: `Ops.Gates.Runs.switched_off_boundaries/1` runs first in the `package_surface` step and raises naming each file and module that `Gatehouse.BoundaryOptOuts.measure/1` finds, so the step holds no baseline for opt-outs. The test writes a scratch package with one checked boundary (passes) and then one `check: [in: false, out: false]` module (fails, naming `packages/scratch/lib/scratch/core.ex` and not the checked file).
  Open: `measure/1` reads the declaring modules from `.gatehouse.exs` `boundary: [uses:]`, so a `use Lagrange.Boundary, check: [in: false` is seen only once the person commit of 1.2 adds `Lagrange.Boundary` there.
  Fault-injection: ops/lib/gates/runs.ex -- `switched_off_boundaries/1` returns `:ok` on any opt-out
  Caught-by: ops/test/surface_step_test.exs -- "a package module whose boundary is switched off fails the step, naming the file"
  Not run: the test, the fault injection and 1.3's re-added opt-out (no-check lane); the orchestrator runs them.
  baseline holds the opt-outs 1.3 reopened; 1.3 empties it

## 2. Baselines shrink

- [x] 2.1 Write `packages/gatehouse/test/gatehouse/package_surface/classes_test.exs` for `platform/FR-145/S1` and `S2` first. Verify red on `main`, where S1 needs an `own-package` row.
  Fault-injection: packages/gatehouse/lib/gatehouse/package_surface.ex -- let `measure/2` write rows for public modules too (`public?: _`)
  Caught-by: packages/gatehouse/test/gatehouse/package_surface/classes_test.exs -- "a public function of a public module nobody names is reported as unused, with no row"
  Red on main: S1 raised "Fr145A.Kernel.helper/0 is documented and only its own package calls it" (the `unhidden` failure); S2 stored `dead Fr145B.Kernel.orphan/0`.
- [ ] 2.2 Drop the `own-package` and `product` classes from the surface writer, rewrite every `surface.baseline`, and delete the exports from `ops/contexts.exs`. Verify 2.1 and that the rows fall to 700 or fewer; record the count as `MEASURED`.
  Deferred (exports only, D5): deleting `exports:` from `ops/contexts.exs` waits for the products' tiers (`state-the-public-surface` 4.2). The writer and the baselines are done.
  Rows: 3,478 to 494 (MEASURED 2026-11-05, `packages/*/surface.baseline` less comments): 149 `dead`, 83 `test-only`, 207 `env`, 38 `option`, 18 `data`, 1 `dslerror`. `env`, `data`, `option` rows and `options.ceiling` were kept at their committed values, not raised by the rewrite.
  Fault-injection: packages/gatehouse/lib/gatehouse/maintain/delete.ex -- dropped the `uses.products != nil` guard
  Caught-by: packages/gatehouse/test/gatehouse/maintain/delete_test.exs -- "with no product checkout read, no function is dead"

## 3. Packages that publish nothing

- [ ] 3.1 Write `ops/test/published_entry_points_test.exs` for `platform/FR-146/S1` and `S2` first. Verify S1 fails on `main`. {tier: standard}
  Deferred: not reached in lane rp-surface3 (time box); its S2 also needs 3.2, which waits for remove-confusing-names.
- [ ] 3.2 Tag the modules Axonn, Reelsberry and the product template name in `lagrange_host` and `live_optimistic`, and regenerate their snapshots. Verify 3.1.
  Deferred: after remove-confusing-names, which renames `lagrange_host` to `lagrange_deploy`; tag `LagrangeDeploy` then.

## 4. One step

- [ ] 4.1 Replace `boundary.packages`, `package_surface` and `registries` in `ops/lib/gates.ex` with one `surface` step by D4, keeping `layers` its own step. Verify `mix precommit` lists one step where three ran and that each of 1.4, 2.1 and 3.1 still fails through it.
  Deferred: not reached in lane rp-surface3 (time box); the merged step carries the Boundary compile of 1.x, so it lands after 1.2.
- [ ] 4.2 Run `mix precommit`, `mix openspec.check` and `openspec validate declare-the-public-surface-in-one-place --strict`.
  Deferred: closes the change; runs after 4.1. `openspec validate --strict` and `mix openspec.check` pass on this lane.
