## 1. Measure

- [ ] 1.1 Write `testing/FR-2046/S1` to `S4` first in `packages/lagrange_browser/priv/template-recorder/structure.test.mjs` over the three fixture pages (plain, over an image, over a canvas) with colours the test states; red while a fact carries no effective background. Then add D1 to `collectFacts` and `effectiveBackground` of D2 to `structure.mjs`. Verify `node --test structure.test.mjs`. {tokens: 50000} {tier: standard}
  Verify: `mix test packages/lagrange_browser/test/template_recorder_test.exs` passes; it holds `testing/FR-2046/S1`, `S2`, `S3` and `S4`, one ExUnit test per id that runs `node --test --test-name-pattern=ID` on the `.mjs` file whose test is named by that id and asserts exit 0. The task adds that file.
  Fault-injection plan: structure.mjs -- take the box's own `st.bg` only: S2 and S3 fail
  Caught-by plan: `structure.test.mjs` `testing/FR-2046/S2` and `S3`
  Oracle: the expected colours come from the fixture's stated fills, not from the function.
- [ ] 1.2 Write `testing/FR-2047/S1` to `S4` first in the same file; red while no ratio exists. Then add the WCAG ratio and the floors of D3. Verify the file. {after: 1.1} {tokens: 30000}
  Verify: `mix test packages/lagrange_browser/test/template_recorder_test.exs` passes; it holds `testing/FR-2047/S1`, `S2`, `S3` and `S4`.
  Fault-injection plan: structure.mjs -- use one floor of 4.5 for all sizes: S2 fails
  Caught-by plan: `structure.test.mjs` `testing/FR-2047/S2`
  Oracle: 2.85 and 4.48 are computed by hand from the stated colours.

## 2. Output

- [ ] 2.1 Write `testing/FR-2048/S1` first beside the shoot step's existing test; then write the findings and the unmeasured count with the structure facts in `shoot.mjs`. Verify that test and `structure.test.mjs`. {after: 1.2} {tokens: 25000} {tier: standard}
  Verify: `mix test packages/lagrange_browser/test/template_recorder_test.exs` passes; it holds `testing/FR-2048/S1`, written in `packages/lagrange_browser/priv/template-recorder/shoot.test.mjs`.
  Fault-injection plan: shoot.mjs -- throw on a finding: S1 fails because the capture fails
  Caught-by plan: the shoot test `testing/FR-2048/S1`

## 3. Consumers and gates

- [ ] 3.1 {orchestrator: Axonn adoption after a pin bump} Follow-up Axonn task list: merge the recorder's `contrast` findings into `design_variants.layout_findings` (`design/FR-422`) as a third fault kind, with a fixture design. Not part of this change's lane. {tokens: 30000}
- [ ] 3.2 Run `mix precommit`, `mix gatehouse.openspec.ids` and `mix openspec.check`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs} {tokens: 8000} {tier: standard}
