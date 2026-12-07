## 1. The check

- [x] 1.1 Write `testing/FR-1537/S1` first in `ops/test/kit_surface_rows_test.exs`, then add the finding of design D1 to `Ops.KitSurface.kit/1`. Verify S1 and the other tests of the file. Fault-injection plan: in `ops/lib/kit_surface.ex`, drop the new finding; S1's first run passes and its assertion fails. Oracle: a row naming a rule that does not exist passes the check. {tokens: 20000}
  Verify: `cd ops && mix test test/kit_surface_rows_test.exs` - 4 tests, 0 failures; S1 was red before the finding existed.
  Fault-injection: ops/lib/kit_surface.ex -- `hygiene_findings/4` dropped `replaces_findings/4` from its result
  Caught-by: ops/test/kit_surface_rows_test.exs:125 -- "a replaced name that is no rule fails" (no finding for `:naps`)

## 2. The rows

- [x] 2.1 Rename the 7 rows of SCR-001 to the hygiene rules that cover their practice and leave the 13 rows whose practice no rule covers with `replaces: []` (SCR-001 option (a)) and regenerate the README table with `mix run --no-start -e 'Ops.KitSurface.write_kit_readme()'`. Verify "the real kit passes its own check" in `ops/test/promoted/publish_the_test_kit_as_one_surface/kit_surface_test.exs`. {no-behavior: data} {tokens: 20000}
  Verify: `cd ops && mix test test/promoted/publish_the_test_kit_as_one_surface/kit_surface_test.exs test/kit_surface_rows_test.exs` - 8 tests, 0 failures. Per SCR-001 option (a): the 7 rows of its rename table now name `sandbox` and `sync_no_reason`; the 13 rows no rule covers (with `hand_built_object_store`) hold `replaces: []`.

## 3. Gates

- [x] 3.1 Run `openspec validate check-each-kit-replaces-name-is-a-rule --strict`, `mix gatehouse.openspec.check` and the lane gate. {no-behavior: gate runs} {tokens: 3000}
  Verify: `openspec validate check-each-kit-replaces-name-is-a-rule --strict` - valid; `mix gatehouse.openspec.check` - exit 0, no finding names this change; `mix format`, `MIX_ENV=test mix compile --warnings-as-errors` - clean. The lane gate is the orchestrator's landing check on 178.
