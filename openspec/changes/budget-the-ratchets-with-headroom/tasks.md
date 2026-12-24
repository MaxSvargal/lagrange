## 1. Bands and hysteresis

- [x] 1.1 Write `verification/FR-1090/S1` to `S4` first in `packages/gatehouse/test/gatehouse/bookkeeping_band_test.exs`; S1 and S2 are red on `main`, where the row is the exact measure and any lower measure lowers it. Then read `band: {pct, floor}` from the kinds table (`headroom: n` as `{0, n}`, `ratchet: :down` as `{0, 0}`) and make `Gatehouse.Bookkeeping.lower_line/4` lower only past two bands, to measure plus one band (design D2, D3). Verify S1 to S4 and the existing `testing/FR-930/S3` test unchanged.
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping.ex -- `lower_line/4` lowers when `count - measure > width` (one band, not two)
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_band_test.exs:20 -- "a small shrink leaves the row"
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping.ex -- `lower_line/4` takes the band's width at the old row, not at the measure
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_band_test.exs:25 -- "a large shrink lowers to measure plus band"
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping.ex -- `band_width/2` uses `0` in place of the floor
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_band_test.exs:37 -- "a headroom count is a floor"

## 2. Doc limits: pools, cold docs, hot docs

- [x] 2.1 Write `verification/FR-1091/S1` and `S2` first in `packages/gatehouse/test/gatehouse/doc_rules_pool_test.exs`, red on `main` where a glob key is not a row. Then let `Gatehouse.DocRules` read glob rows as one summed limit and refuse a file two rows match (design D4). Verify S1 and S2.
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_rules/limits.ex -- a pool's size is its largest member, not the sum
  Caught-by: packages/gatehouse/test/gatehouse/limits_attribution_test.exs:40 -- "a pool member touches the pool"
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_rules/limits.ex -- an overlap is reported only for a file three rows match
  Caught-by: packages/gatehouse/test/gatehouse/doc_rules_pool_test.exs:37 -- "a file in two rows fails naming both"
- [x] 2.2 Write `verification/FR-056/S1` to `S5` first in `packages/gatehouse/test/gatehouse/doc_rules_test.exs`, replacing the rule-count and exact-lowering cases. Then drop the rule count and `rules.count` from `docs.rules`, skip docs declared cold, and lower rows through task 1.1's band. Verify S1 to S5 and `testing/FR-059/S3`.
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_rules.ex -- `main/2` lowers with a band of `0`, to the exact size
  Caught-by: packages/gatehouse/test/gatehouse/doc_rules_test.exs:163 -- "write only lowers, and only past two bands"
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_rules.ex -- `warm = docs`, so a cold doc is measured
  Caught-by: packages/gatehouse/test/gatehouse/doc_rules_test.exs:179 -- "a cold doc has no row and is never reported"
- [x] 2.3 Write `verification/FR-1094/S1` and `S2` first in `packages/gatehouse/test/gatehouse/doc_rules_hot_test.exs`, red on `main` where every doc is report-only. Then fail `docs.rules` for a hot doc over its row when the diff touches it (design D6). Verify S1 and S2.
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_rules/limits.ex -- a row is judged whether or not the diff touched it
  Caught-by: packages/gatehouse/test/gatehouse/doc_rules_hot_test.exs:25 -- "a lane that did not touch it passes"
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_rules/limits.ex -- `over/4` returns a note for a hot doc (`if false`)
  Caught-by: packages/gatehouse/test/gatehouse/doc_rules_hot_test.exs:16 -- "growing the always-loaded doc fails the diff, naming its size and row"

## 3. Attribution and the owner report

- [x] 3.1 Write `verification/FR-1092/S1` to `S4` first in `packages/gatehouse/test/gatehouse/limits_attribution_test.exs`, and `testing/FR-059/S1`, `S2` and `S7` in `packages/gatehouse/test/gatehouse/reported_overflow_test.exs`, over a fixture repository with a base commit; S1, S4 and S7 are red on `main`. Then compute the touched files once per run from the base diff the hygiene rules already use, and count a limit finding only when a touched file is one its row measures; a run with no base counts all (design D5, D7). Verify the seven scenarios.
  Fault-injection: packages/gatehouse/lib/gatehouse/touched.ex -- `files/1` answers `:all` even with a base, so every overrun is the lane's
  Caught-by: packages/gatehouse/test/gatehouse/limits_attribution_test.exs:19 -- "an untouched overrun is not the lane's"
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_rules/limits.ex -- a pool's size is its largest member, so a member's growth does not overrun the pool
  Caught-by: packages/gatehouse/test/gatehouse/limits_attribution_test.exs:40 -- "a pool member touches the pool"
  Fault-injection: packages/gatehouse/lib/gatehouse/touched.ex -- as above, every file counted as touched
  Caught-by: packages/gatehouse/test/gatehouse/limits_attribution_test.exs:61 -- "a new violation in a touched file names that file alone"
- [ ] 3.2 Write `verification/FR-1092/S5` and `S6` first in `packages/gatehouse/test/gatehouse/limits_report_test.exs`, with the more-read doc the smaller one. Then add `mix gatehouse.limits`, reading rows, owners and `mix gatehouse.docs_reads` output (design D9). Verify S5 and S6.
  Fault-injection: packages/gatehouse/lib/gatehouse/limits.ex -- `rank/2` orders by size alone when reads are given
  Caught-by: packages/gatehouse/test/gatehouse/limits_report_test.exs:21 -- "the owner report lists every overrun, the more-read doc first"
  Blocked: `mix gatehouse.limits` ranks by reads when given them, and says none were found otherwise; reading them from `mix gatehouse.docs_reads` waits on `move-the-migration-check-and-dev-doubles-to-their-packages` task 4.1, which ships that task in `gatehouse`.

## 4. Raises are decisions

- [x] 4.1 Write `verification/FR-1093/S1` and `S4`, and `testing/FR-059/S5`, first in `packages/gatehouse/test/gatehouse/bookkeeping_raise_test.exs`; S1 is red on `main`. Then fail a limit row whose value is above its base value without a `# change:` tail (design D8). Verify the three scenarios.
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping/raises.ex -- `above?/2` compares `n < o`, so a raise reads as none and a fall as a raise
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_raise_test.exs:29 -- "a raise without a tail fails, naming the row and the tail"
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_raise_test.exs:62 -- "a new row needs no tail, and a lowered one is no raise"
- [x] 4.2 Write `verification/FR-1093/S2` and `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/raise_decided_test.exs`. Then make `mix openspec.check` resolve each raised row's change, open or archived, and require its design to name the row's file or glob. Verify S2 and S3.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/raise_decided.ex -- the design check reads `unless true or ...`, so the design is never read
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/raise_decided_test.exs:54 -- "a change that never decided it fails, naming the change and the file"

## 5. Counts and specs

- [x] 5.1 Rewrite `testing/FR-053/S4` in `packages/gatehouse/test/gatehouse/source_rules_test.exs`. Then stop failing the step on a hygiene count over its row; added-line hits still fail. Verify S1 to S8.
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/test_hygiene.ex -- the `hygiene_ceiling` finding carries `report: false`
  Caught-by: packages/gatehouse/test/gatehouse/source_rules_test.exs:252 -- "the ceiling only falls, and a count over its row is reported, not failed"
- [x] 5.2 Rewrite `verification/FR-071/S1` to `S3` in `packages/gatehouse_openspec/test/gatehouse/open_spec/spec_bytes_test.exs` and delete the `S4` rounding test that `pay-down-the-ratchet-rows` added. Then read one spec cap from the gate configuration and no per-spec rows. Verify S1 to S3.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/spec_bytes.ex -- with a cap set, `findings/1` still reads the `bytes:` rows
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/spec_bytes_test.exs:24 -- "a spec over the cap is reported naming the file, its size and the cap, and passes"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/spec_bytes.ex -- `write/1` lowers the rows with a cap set
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/spec_bytes_test.exs:49 -- "--write under a cap writes no row and names the row file as no longer read"

## 6. Migration and coordination

- [ ] 6.1 If `split-the-testing-capability` has archived, move the `testing/FR-059` delta to `specs/gates/spec.md` and rerun `openspec validate budget-the-ratchets-with-headroom --strict`. {tier: standard}
  {no-behavior: delta placement}
  Blocked: `split-the-testing-capability` has not archived (checked 2026-11-06); the `testing/FR-059` delta stays in `specs/testing/spec.md`.
- [x] 6.2 (person) In `.gatehouse.exs`, declare `band:` for each budget kind, the violation-count kinds, `tier: :hot` for the hot set of owner decision 2, the cold doc globs and the spec cap per owner decision 1; delete `openspec/specs/bytes.ceiling`. Verify `mix gatehouse.limits` lists every kind with its band.
  Applied 2026-11-06 from `person/001-declare-bands-tiers-and-spec-cap.patch` on the owner's answer in the orchestrator chat ("apply", recommended option); `mix gatehouse.limits` lists `docs/agents/bytes.ceiling` and `ops/baselines/memory.tsv` at band 10% or 512, the options ceilings at 10% or 1, the rest exact; no doc is over its row. `ops/test/gates/budget_bands_test.exs` names each decision, since dropping one leaves every gate green.
  Fault-injection: replaced `band: {10, 512}` with `ratchet: :down` on the doc bytes entry in `.gatehouse.exs`; then replaced `spec_cap: 160_000` with the old `bytes:` row file.
  Caught-by: ops/test/gates/budget_bands_test.exs:23 (band) and :33 (spec cap); the second also fails `dead_paths` ("openspec.bytes names `openspec/specs/bytes.ceiling`, which matches nothing").
- [x] 6.3 Rewrite the Lagrange budget rows as the design's migration table says, in one commit holding only row files, and delete `docs/agents/rules.count`. Verify `mix docs.rules` on `main` with no base prints only `gates.md` and `measurements.md`.
  {no-behavior: row data}
  Measured 2026-11-06: `gates.md` (4432) and `codemap.md` (1714) shrank when their tables left git, so no doc is over its row with or without a base; the raised rows end `# change: budget-the-ratchets-with-headroom`. `docs/agents/rules.count` is read by nothing now, but `.gatehouse.exs` still names it under `docs: [count:]` and `dead_paths` fails on a named path that is gone, so its deletion travels in the task 6.2 patch.
- [ ] 6.4 Run the same migration in Axonn and in Reelsberry, one commit each, attended. Verify each product's `mix precommit`.
  {no-behavior: row data}
  Blocked: runs in the Axonn and Reelsberry checkouts, outside this repository, attended.
- [x] 6.5 Replace the agent-doc text that tells agents to lower or raise rows by hand with one line pointing at `mix gatehouse.limits`, keeping each touched doc smaller than before. Verify `mix docs.rules`.
  {no-behavior: docs}

## 7. Measure and gate

- [ ] 7.1 Two weeks after task 6.3, measure the proposal's metric: ratchet tool calls a week in lanes whose task is not ratchet work (lane transcripts), commits touching only ratchet files (git log), and gate runs carrying a limit warning (`Gatehouse.Catches` ledger). Record each with `MEASURED <date>` in `docs/measurements/2026.md` and in this design's "What the new model saves".
  {no-behavior: measurement only}
  Blocked: due two weeks after task 6.3 (2026-11-20).
- [x] 7.2 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate budget-the-ratchets-with-headroom --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
