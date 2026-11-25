## 1. The column

- [ ] 1.1 Write `test-kit/FR-003/S1` and `S2` first in `ops/test/kit_surface_proves_test.exs` over a fixture kit with one surface row and its example; red while `Ops.KitSurface.kit_table/1` writes four columns. Then read each row's example keys with `Gatehouse.Tests.SuiteChecks.tests/2` and the root's key tags, add the `Proves` column to `kit_table/1` by design D1, and let the existing README comparison report a stale cell. Verify S1, S2 and `ops/test/promoted/publish_the_test_kit_as_one_surface/kit_surface_test.exs`. Fault-injection plan: keep a key's behaviour suffix in the cell; S1 lists `testing/FR-296/S2/a-case` and fails. Oracle: a cell from the first key only passes a one-key example and fails S1. {tokens: 25000}
- [ ] 1.2 Regenerate the table with `Ops.KitSurface.write_kit_readme/1`. Verify the `assert_isolated/2` row of `packages/lagrange_test_kit/README.md` lists `testing/FR-296/S1` and the kit surface check passes. {no-behavior: generated README text}

## 2. Gates

- [ ] 2.1 Run `openspec validate name-the-scenarios-each-kit-entry-proves --strict` and `mix gatehouse.openspec.check`. {no-behavior: gate runs}
