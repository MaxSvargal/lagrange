## Why

The owner asked on 2026-11-29 (translated): "Why not a gate? What else is implemented as a test when it could be a useful gate? This can be optimized too!", and, on the red main, "agreed, apply".

Main stayed red for hours on 2026-11-29 because a test that reads the source tree was never selected. `lagrange@2dc4f0ba6:packages/lagrange_loop/test/async_modules_test.exs:17` lists every `*_test.exs` of the loop package by `Path.wildcard` and asserts each module's async flag. Affected selection keys a test by the files its closure names (`packages/gatehouse/lib/gatehouse/tests/closure.ex:1`); a glob with `**` is no edge, so new `async: false` modules landed (train198, the lgcanary hotfix) without the guard running, and the next full run failed it. Commit `249596064` fixed the modules, not the hole.

The inventory of lane lgtreegate-1129 (design.md, Evidence) found 125 Lagrange test files and 32 RESHER test files that check source text instead of calling code. Only `@moduletag closure: :tree` files make their closure the whole source tree (`packages/gatehouse/lib/gatehouse/tests/closure.ex:111`), and only 20 carry it; the rest run only when their own text changes. A text check is cheap and belongs where the tree is read once for every rule: the `:source_rules` step (`packages/gatehouse/lib/gatehouse/steps.ex:224`), whose Lagrange entry ran only when a listed path changed (`lagrange@2dc4f0ba6:ops/lib/gates.ex:592`).

## What Changes

- **Selection catches tree walkers first (`testing/FR-1624`).** A test tagged `closure: :tree`, or holding a line where a listing call meets a project path, is a tree walker. Its key holds the listing of every source and test path, and `mix gatehouse.affected --since`/`--since-base` selects every walker when the diff adds, removes or renames a source or test file. No guard is skipped again while checks move.
- **Text checks are declared rows of the `:source_rules` step (`testing/FR-1625`).** `Gatehouse.SourceRules.Declared` runs the rows of the file `source_rules: [declared:]` names (`ops/declared_rules.exs` in Lagrange), each citing the requirement it keeps. The Lagrange step declares `tree:` instead of `paths:`, so it runs on every gate whatever the diff. A moved test becomes a fixture test of its row and reads no tree path. This change moves the loop's async check and five name checks; the rest of the inventory moves by task 3.2.
- **Products get the same (`testing/FR-1626`).** `lagrange_test_kit` ships `Declared` under the product preset, so a product declares rows without a module.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1624`, `testing/FR-1625` and `testing/FR-1626` (added).

## Non-Goals

- Deleting the moved test files. `test_integrity` refuses an agent's commit that drops assertion lines (`packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:1`), and each row needs a fixture proof anyway, so each test is rewritten in place as its row's fixture test.
- The RESHER moves: a product lane takes the RESHER list of design.md, Evidence item 5, once this lands and RESHER's pin moves.
- The trainq hotfix verb, which lives outside the platform and runs only `step:affected`; adding `precommit-step:source_rules` there is an orchestrator follow-up.

## Metric

- Tree-reading Lagrange test files: 125 on 2026-11-29. Target 0 walkers left with an `easy` move four weeks after this lands.
- Probe: `git grep -lP '(Path\.wildcard|File\.ls)\b.*(__DIR__|@root)' -- 'packages/*/test/**_test.exs' 'ops/test/**_test.exs' | wc -l` on main prints a figure below 60 (exit 0, read-only).
- Owner: orchestrator.

## Impact

- `packages/gatehouse`: `Gatehouse.Tests.Settings` (`walk:`), `Gatehouse.Tests.Closure` (walkers, the listing entry, `listing:`), `Gatehouse.Tests.Affected.since/2`, the new `Gatehouse.SourceRules.Declared`, `Gatehouse.SourceRules.config_path/1`, `api.snapshot`.
- `ops`: `ops/lib/gates.ex` (`tree:` for `source_rules`), the new `ops/declared_rules.exs`, three rows fewer in `ops/baselines/old_names.tsv`, `.gatehouse.exs`.
- `packages/lagrange_test_kit`: `mix.exs` ships `Declared`.
- Rewritten tests: `packages/lagrange_loop/test/async_modules_test.exs`, `packages/lagrange_engine/test/lagrange/engine/key_test.exs`, `packages/lagrange_model_access/test/lagrange_media/providers/gemini_endpoint_test.exs`, `packages/lagrange_hosting/test/lagrange/hosting/boundary_test.exs`, `ops/test/promoted/split_the_framework_into_its_own_repo/package_names_no_repo_path_test.exs`, `ops/test/promoted/split_the_framework_into_its_own_repo/package_names_no_product_app_test.exs`.
