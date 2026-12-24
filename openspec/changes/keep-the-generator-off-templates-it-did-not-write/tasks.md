## 1. The account bar as a component

- [ ] 1.1 Turn `Sources.nav/1` into the `AccountBar` component by design D3 and add the base layout's marker. Verify `platform/FR-232/S3` in `packages/lagrange_gen/test/lagrange_gen/accounts_test.exs` and the regenerated goldens. Oracle: the rendered layout of a signed-in person shows the same links as the current golden. {tier: standard}
  Fault-injection: the component drops the organization switch, and then the organizations golden differs.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/accounts_test.exs`.

## 2. Owned templates only

- [ ] 2.1 Write `platform/FR-232/S1`, `S2` and `S4` first in the same file; S1 and S2 are red where `gated/4` and `edits/2` rewrite drawn files. Then add `owned_template?/2` by D1 and the notices by D2. Verify S1 to S4 and the accounts goldens. Oracle: the drawn files' bytes after the wire equal their bytes before; the report's set of `{path, line}` equals the skipped edits; S4's submission is refused by the role policy and the repo holds no new row.
  Fault-injection: `owned_template?/2` reads any `data-generated` in the file instead of the first element's, and then a drawn template holding a generated form is treated as owned.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/accounts_test.exs`.

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm `platform/FR-232` is still this change's, renumbering spec, contract and tasks if another change took it. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-the-generator-off-templates-it-did-not-write --strict`. Verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
