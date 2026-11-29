## 1. Read the configured rule set

- [x] 1.1 Write `testing/FR-055/S6` first in `ops/test/kit_surface_rows_test.exs`: a fixture root under `tmp_dir` whose `.gatehouse.exs` names a rows module of three rules (one `instead` an `~s()` sigil) and that also holds a ruleless `packages/a/lib/a/test_hygiene.ex`. It is red on the base, which reads the ruleless file. Then make the default `hygiene:` of `Ops.KitSurface.kit/1` the `rows:` module of `source_rules: [hygiene:]` (design D1): accept a module or a path, read a module through `rules/0`, set `file:` to the module's name, and delete `hygiene_file/1`. Verify S6, and that `ops/test/promoted/publish_the_test_kit_as_one_surface/kit_surface_test.exs` "the real kit passes its own check" now fails naming `sandbox`, `tmp_dir`, `link` and `sync_no_reason`, the oracle that the real rows are read. Oracle for S6: going back to the glob reads no rule and S6 passes nothing. {tokens: 40000}
  Verified 2026-11-26 on lane/kittails-1126 (base land/mergewave5-1126 431f1b630): the code landed on main in ff61d14e6 (`configured_rows/1`, `hygiene_findings/3` over a module's `rules/0`, `hygiene_file/1` gone); S6 is `ops/test/kit_surface_rows_test.exs:56`. The suites ran in the trains that carried ff61d14e6, not in this lane.
  Fault-injection: ops/lib/kit_surface.ex -- the default rule source back to the first packages/*/lib/**/test_hygiene.ex
  Caught-by: ops/test/kit_surface_rows_test.exs:56 (testing/FR-055/S6)

## 2. Put a rule on the surface by its entry

- [x] 2.1 After 1.1, write `testing/FR-055/S7` and `S8` first beside S6. Then extend `on_surface?/2` (design D2 and D4): a rule passes when an entry's `replaces:` holds its name, `@tag name: value` reads by `name`, and a row with `kit: false` is skipped. Verify S7 and S8, and the existing S3 test in `kit_surface_test.exs`. Oracle: dropping the `replaces:` edge fails S7; parsing the whole `tmp_dir: value` as the tag fails S8; ignoring `kit: false` fails S8. {tokens: 40000}
  Verified 2026-11-26 on lane/kittails-1126: on main since ff61d14e6 (`replaced?/2`, the `@tag` clause of `on_surface?/2` splitting at the first colon or space, `kit != false` in `rule_findings/3`); S7 is `ops/test/kit_surface_rows_test.exs:70`, S8 is `:88`, S3 stays in `kit_surface_test.exs:192`.
  Fault-injection: ops/lib/kit_surface.ex -- a kit: false row no longer skipped
  Caught-by: ops/test/kit_surface_rows_test.exs:88 (testing/FR-055/S8)

## 3. Decide each real rule

- [x] 3.1 After 2.1, apply design D3: add `:sandbox` and `:sync_no_reason` to the `replaces:` of the `use LagrangeTestKit.DataCase` row of `LagrangeTestKit`'s `@surface` and regenerate its README table with `mix run --no-start -e 'Ops.KitSurface.write_kit_readme()'`; add `kit: false` to the `:link` row of `LagrangeGen.TestHygiene` and the optional `kit` key to its `@type row` and moduledoc; mark `link` "(not kit-facing)" in the rule table of `docs/agents/testing-practices.md`; add one CHANGELOG line to `packages/lagrange_gen` and one to `packages/lagrange_test_kit`. Verify "the real kit passes its own check" passes with no change to that test, and `packages/lagrange_gen/test/lagrange_gen/test_hygiene_sandbox_test.exs` still passes. Oracle: removing `:sandbox` from the DataCase row brings back exactly the `sandbox` finding. {tokens: 30000}
  Verified 2026-11-26 on lane/kittails-1126: on main since ff61d14e6; the DataCase row replaces `:sandbox` and `:sync_no_reason` (`packages/lagrange_test_kit/lib/lagrange_test_kit.ex:38`), `:link` and `:git_init_branch` carry `kit: false` (`packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex:158`, `:168`), `@type row` has the optional `kit` key (`:197`), and `docs/agents/testing-practices.md:46` marks `link` (not kit-facing).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit.ex -- :sandbox dropped from the DataCase row's replaces:
  Caught-by: ops/test/promoted/publish_the_test_kit_as_one_surface/kit_surface_test.exs:162 -- "the real kit passes its own check" names the sandbox rule

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `openspec validate read-the-kit-hygiene-rows-from-lagrange-gen --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify each exits 0, and `package_surface` prints `the test kit's surface holds`. {no-behavior: gate runs; no logic}
