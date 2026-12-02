## 1. The check

- [x] 1.1 Write `testing/FR-1637/S1` first in `ops/test/kit_surface_rows_test.exs`, then add the finding of design D1 to `Ops.KitSurface.kit/1`. Verify S1 and the other tests of the file. Fault-injection plan: in `ops/lib/kit_surface.ex`, drop the new finding; S1's first run passes and its assertion fails. Oracle: a row naming a rule that does not exist passes the check. {tokens: 20000}
  Verify: `mix test ops/test/kit_surface_rows_test.exs` (not run in this lane: operator mode).
  Fault-injection: ops/lib/kit_surface.ex -- `rule_findings/3` drops `replaced_findings/3`
  Caught-by: ops/test/kit_surface_rows_test.exs -- testing/FR-1637/S1 "a replaced name that is no rule fails"

## 2. The rows

- [x] 2.1 Rename or drop each of the 12 names of design, Evidence (D2) in the kit's surface rows and regenerate the README table with `mix run --no-start -e 'Ops.KitSurface.write_kit_readme()'`. Verify "the real kit passes its own check" in `ops/test/promoted/publish_the_test_kit_as_one_surface/kit_surface_test.exs`. {no-behavior: data} {tokens: 20000}
  Done by `scr/001` option (a): the 7 rows it names renamed to `sandbox` and `sync_no_reason`, the 13 rows no rule covers left with `replaces: []`; the README table edited to what `kit_table/1` prints for those rows (`mix run` not run in this lane: operator mode).
  Verify: "the real kit passes its own check" in `ops/test/promoted/publish_the_test_kit_as_one_surface/kit_surface_test.exs` (not run in this lane).

## 3. Gates

- [ ] 3.1 Run `openspec validate check-each-kit-replaces-name-is-a-rule --strict`, `mix gatehouse.openspec.check` and the lane gate. {no-behavior: gate runs} {tokens: 3000}
