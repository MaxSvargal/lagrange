## 1. Forbidden characters

- [ ] 1.1 Write `verification/FR-1223/S1` to `S3` first in `packages/gatehouse/test/gatehouse/text_forbid_test.exs` over a fixture tree; red while `Gatehouse.Text` reads no `forbid:`. Then add `forbid:` validation and the `text:`, `strings:` and `strings_with:` scopes to `Gatehouse.Text` by design D1 and D2, reusing its one file listing. Verify S1 to S3 and the existing `text_test.exs`. Fault-injection plan: scan `strings:` files line by line instead of by literal; S1 fails on the comment line 9 and the `@moduledoc` line 2. Oracle: a scan that skips `skip:` only for `text:` passes S1 and fails S2. {tokens: 40000}
- [ ] 1.2 Write `verification/FR-1223/S4` first in the same file; red while `mix gatehouse.fix` does not touch text. Then add `Gatehouse.Text.fix/1`, called from `Gatehouse.Gates.fix/2`, replacing by byte range of the scoped node. Verify S4 and the `gatehouse.fix` tests. Fault-injection plan: replace with `String.replace/3` over the whole file; S4's untouched-bytes assertion fails on the comment and the doc. Oracle: a repair that is not idempotent fails S4's second run. {tokens: 30000}
- [ ] 1.3 Measure `mix gatehouse.step text` on this tree with a dash rule over `lib/**/*.ex` and record `MEASURED <date>` with the figure in `docs/agents/measurements.md`. {no-behavior: a measurement} Verify the step stays within the 63 s of design Context and the entry exists. {tokens: 10000}

## 2. Test headers and comment ratio

- [ ] 2.1 Write `verification/FR-1224/S1` to `S3` first in `packages/gatehouse/test/gatehouse/source_rules/test_headers_test.exs`; red with no module. Then add `Gatehouse.SourceRules.TestHeaders` and list it in `preset_modules/1`. Verify S1 to S3. Fault-injection plan: look through the whole file, not the first `within:` lines; S2 fails on the line-6 header. Oracle: a check that accepts `# protects:` with nothing after passes S1 and fails S2. {tokens: 25000}
- [ ] 2.2 Write `verification/FR-1225/S1` to `S3` first in `.../comment_ratio_test.exs`; red with no module. Then add `Gatehouse.SourceRules.CommentRatio` and list it in `preset_modules/1`. Verify S1 to S3. Fault-injection plan: divide by all lines, not non-blank ones; S2 fails. Oracle: `>=` for `>` fails nothing in S1, so S1 uses a file at exactly `max:` as a third case. {tokens: 25000}

## 3. Docs and gates

- [ ] 3.1 Document the three keys and the `rule/2` and `forbids/5` recipes of design D4 and D5 in `packages/gatehouse/usage-rules.md`. {no-behavior: documentation} Verify `mix gatehouse.step doc_links` and the docs bytes ceiling stay green. {tokens: 10000}
- [ ] 3.2 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate let-a-product-configure-its-text-and-source-rules --strict`; confirm `ops/baselines/gate_steps.tsv` gained no row. {no-behavior: the final check} Verify all four exit 0. {tokens: 10000}
