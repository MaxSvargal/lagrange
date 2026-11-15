## 1. The check

- [ ] 1.1 Write `verification/FR-1292/S1` and `S2` first in `packages/gatehouse/test/gatehouse/append_only_attributes_test.exs` with a temporary repository; both red on the base, which has no such check. Then add `Gatehouse.AppendOnly.Attributes` and the `append_only:` setting (design D1, D2). Verify S1 and S2. Oracle: a check that accepts any non-empty `merge` value passes S1 and fails S2.

## 2. The generated product

- [ ] 2.1 After 1.1, declare `docs/agents/measurements.md` and `openspec/lessons.tsv` in `packages/lagrange_gen/priv/base/.gatehouse.exs`, write their `merge=union` lines into the generated `.gitattributes`, and add the check to both ladders. Verify `mix lagrange.gen` output for a fresh product passes `mix precommit`, and removing a line makes it fail.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate union-merge-append-only-logs --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
