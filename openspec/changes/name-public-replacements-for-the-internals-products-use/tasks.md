## 1. Measure

- [ ] 1.1 List every product reference to the four modules with `mix gatehouse.tier --consumers` in Axonn and Reelsberry. Verify: the table of files and call shapes is in this change. {no-behavior: a recorded list}

## 2. Public entry points

- [ ] 2.1 Add `Lagrange.Platform.verify/0` delegating to the boot check and each extension's `:boot` callback. Verify: a test with a fixture extension whose `:boot` fails sees the failure in the result.
- [ ] 2.2 Add `Lagrange.Product.channels/1` with the unfiltered option. Verify: a test asserts the unfiltered list holds a channel the default list hides.
- [ ] 2.3 Add `Lagrange.Platform.Release.template_files/0` and `Lagrange.Engine.Runs.reconcile/1`. Verify: each returns what the internal call returns, asserted by a test that calls both.
- [ ] 2.4 Tag all four internal, add the `api.snapshot` rows and one changelog entry. Verify: `mix gatehouse.api` and the tier gate pass.

## 3. Callers

- [ ] 3.1 Add the upgrader step rewriting the four call shapes. Verify: on a copy of Axonn, `mix compile --warnings-as-errors` passes and the named internal count falls by the measured amount.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate name-public-replacements-for-the-internals-products-use --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
