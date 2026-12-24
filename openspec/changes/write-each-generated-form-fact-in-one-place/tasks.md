## 1. One style module

- [x] 1.1 Write `platform/FR-243/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/forms_test.exs`; red where forms carry no class. Then add the template and the class attributes by design D1. Regenerate the goldens. Verify S1, S2 and the goldens. Oracle: for each rendered form, the set of elements with a class equals the set of visible parts, and each class equals the style module's for its part.
  Fault-injection: the hidden `id` input gets the input class, and then S1 finds a hidden input with a class.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/forms_test.exs`.
  Verify line: written in the no-check batch lane from the kept loop work of refs/loop/c477922f/1.1; S1, S2 and the goldens run at the orchestrator's end-of-batch check (no golden holds a generated operation form, so none was regenerated).

## 2. Inputs once

- [x] 2.1 Write `platform/FR-244/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/operations_test.exs`; S1 is red where the clause inlines the list. Then change `entry/1`, the clauses in `Operations` and `Operations.Scoped`, and `OperationTest` by D2. Verify S1, S2, the goldens and the promoted generated-test suite. Oracle: a count of the literal input list in the generated dispatcher equals 1; S2's row read from the repo holds the third value.
  Fault-injection: `inputs/1` returns the inputs without the files, and then an upload operation drops its file.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/operations_test.exs`.
  Verify line: written in the no-check batch lane from the kept loop work of refs/loop/e20079bf/2.1; S1, S2, the goldens and the promoted suite run at the orchestrator's end-of-batch check.

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm `platform/FR-243` and `FR-244` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate write-each-generated-form-fact-in-one-place --strict`. Verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
