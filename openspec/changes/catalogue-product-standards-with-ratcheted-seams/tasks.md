## 1. Read the catalogue

- [ ] 1.1 Write `verification/FR-1255/S1` and `verification/FR-1255/S2` first in `packages/gatehouse/test/gatehouse/standards_test.exs`; red while no module reads `standards:`. Then add `Gatehouse.Standards.rows/1` and `check/1` (whole row, unique code, gate resolved by kind) and call `check/1` from `Gatehouse.SourceRules.run/1` when the section is set. Verify S1, S2 and that a project with no `standards:` section runs the step unchanged. {tokens: 40000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/standards.ex -- resolve a `{:source_rule, name}` gate as present whatever `names/1` lists
  Caught-by: packages/gatehouse/test/gatehouse/standards_test.exs -- a row whose rule was deleted fails naming its code

## 2. Count the seams

- [ ] 2.1 Write `verification/FR-1256/S1` and `verification/FR-1256/S2` first in `packages/gatehouse/test/gatehouse/standards_ceiling_test.exs`; red while a seam list of any length passes. Then count each row's seams, compare with its keyed ceiling row and add the standards ceilings file to the `ratchets:` example in `docs/agents/gates.md`. Verify S1, S2 and that `mix gatehouse.limits` lists the rows. {tokens: 40000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/standards.ex -- compare with `>=` the ceiling instead of `>` so one seam over passes
  Caught-by: packages/gatehouse/test/gatehouse/standards_ceiling_test.exs -- four seams over a ceiling of 3 fail naming both numbers

## 3. Name the standard in a finding

- [ ] 3.1 Write `verification/FR-1257/S1` and `verification/FR-1257/S2` first in `packages/gatehouse/test/gatehouse/standards_report_test.exs`; red while a finding prints only its rule. Then add `standard:` and `doc:` to a finding of a catalogued rule and extend `describe/1`. Verify S1, S2 and the existing `source_rules_test.exs`. {tokens: 30000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules.ex -- `describe/1` prints the code of the first catalogue row whatever the rule
  Caught-by: packages/gatehouse/test/gatehouse/standards_report_test.exs -- a hit of an uncatalogued rule prints no code

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate catalogue-product-standards-with-ratcheted-seams --strict`; run `mix gatehouse.openspec.check`. {tokens: 15000}
