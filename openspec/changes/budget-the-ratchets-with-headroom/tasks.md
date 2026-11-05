## 1. Bands and hysteresis

- [ ] 1.1 Write `verification/FR-1090/S1` to `S4` first in `packages/gatehouse/test/gatehouse/bookkeeping_band_test.exs`; S1 and S2 are red on `main`, where the row is the exact measure and any lower measure lowers it. Then read `band: {pct, floor}` from the kinds table (`headroom: n` as `{0, n}`, `ratchet: :down` as `{0, 0}`) and make `Gatehouse.Bookkeeping.lower_line/4` lower only past two bands, to measure plus one band (design D2, D3). Verify S1 to S4 and the existing `testing/FR-930/S3` test unchanged.
  Fault-injection (planned): `lower_line/4` lowers whenever measure plus band is below the row (one band, not two)
  Caught-by (planned): `bookkeeping_band_test.exs` - "a small shrink leaves the row" (S2)
  Fault-injection (planned): the band is a percentage of the old row, not of the measure
  Caught-by (planned): `bookkeeping_band_test.exs` - "a large shrink lowers to measure plus band" (S3 reads 6880, not 6600)
  Fault-injection (planned): the floor is ignored when a percentage is declared, or a headroom count reads as a percentage
  Caught-by (planned): `bookkeeping_band_test.exs` - "a headroom count is a floor" (S4)

## 2. Doc limits: pools, cold docs, hot docs

- [ ] 2.1 Write `verification/FR-1091/S1` and `S2` first in `packages/gatehouse/test/gatehouse/doc_rules_pool_test.exs`, red on `main` where a glob key is not a row. Then let `Gatehouse.DocRules` read glob rows as one summed limit and refuse a file two rows match (design D4). Verify S1 and S2.
  Fault-injection (planned): a glob row is checked per matching file against the whole row
  Caught-by (planned): `doc_rules_pool_test.exs` - "text moves inside a pool" (S1)
  Fault-injection (planned): the first matching row wins and the overlap is not reported
  Caught-by (planned): `doc_rules_pool_test.exs` - "a file in two rows" (S2)
- [ ] 2.2 Write `verification/FR-056/S1` to `S5` first in `packages/gatehouse/test/gatehouse/doc_rules_test.exs`, replacing the rule-count and exact-lowering cases. Then drop the rule count and `rules.count` from `docs.rules`, skip docs declared cold, and lower rows through task 1.1's band. Verify S1 to S5 and `testing/FR-059/S3`.
  Fault-injection (planned): `mix docs.rules --write` still lowers a row to the exact size
  Caught-by (planned): `doc_rules_test.exs` - "write only lowers" (S4 row reads 9000, not 9900)
  Fault-injection (planned): a cold doc is still measured and gets a row on `--write`
  Caught-by (planned): `doc_rules_test.exs` - "a cold doc has no row" (S5)
- [ ] 2.3 Write `verification/FR-1094/S1` and `S2` first in `packages/gatehouse/test/gatehouse/doc_rules_hot_test.exs`, red on `main` where every doc is report-only. Then fail `docs.rules` for a hot doc over its row when the diff touches it (design D6). Verify S1 and S2.
  Fault-injection (planned): a hot doc over its row fails every run, touched or not
  Caught-by (planned): `doc_rules_hot_test.exs` - "a lane that did not touch it" (S2)
  Fault-injection (planned): a hot overrun is only warned
  Caught-by (planned): `doc_rules_hot_test.exs` - "growing the always-loaded doc" (S1)

## 3. Attribution and the owner report

- [ ] 3.1 Write `verification/FR-1092/S1` to `S4` first in `packages/gatehouse/test/gatehouse/limits_attribution_test.exs`, and `testing/FR-059/S1`, `S2` and `S7` in `packages/gatehouse/test/gatehouse/reported_overflow_test.exs`, over a fixture repository with a base commit; S1, S4 and S7 are red on `main`. Then compute the touched files once per run from the base diff the hygiene rules already use, and count a limit finding only when a touched file is one its row measures; a run with no base counts all (design D5, D7). Verify the seven scenarios.
  Fault-injection (planned): the touched set is the staged diff only, so a lane's earlier commits are not its own
  Caught-by (planned): `limits_attribution_test.exs` - "a touched overrun is the lane's" (S2, with the edit committed before the run)
  Fault-injection (planned): a pool row is matched against its glob text, not its member files
  Caught-by (planned): `limits_attribution_test.exs` - "a pool member touches the pool" (S3)
  Fault-injection (planned): a violation count compares the whole package count with its row
  Caught-by (planned): `limits_attribution_test.exs` - "a new violation in a touched file" (S4 prints untouched modules)
- [ ] 3.2 Write `verification/FR-1092/S5` and `S6` first in `packages/gatehouse/test/gatehouse/limits_report_test.exs`, with the more-read doc the smaller one. Then add `mix gatehouse.limits`, reading rows, owners and `mix gatehouse.docs_reads` output (design D9). Verify S5 and S6.
  Fault-injection (planned): the report orders by size alone
  Caught-by (planned): `limits_report_test.exs` - "the owner report lists every overrun" (S5)
  Fault-injection (planned): a missing transcript directory raises
  Caught-by (planned): `limits_report_test.exs` - "no reads available" (S6)

## 4. Raises are decisions

- [ ] 4.1 Write `verification/FR-1093/S1` and `S4`, and `testing/FR-059/S5`, first in `packages/gatehouse/test/gatehouse/bookkeeping_raise_test.exs`; S1 is red on `main`. Then fail a limit row whose value is above its base value without a `# change:` tail (design D8). Verify the three scenarios.
  Fault-injection (planned): the raise is compared with the working tree's previous write, not the base
  Caught-by (planned): `bookkeeping_raise_test.exs` - "a raise without a tail" (S1, raised in an earlier commit of the lane)
  Fault-injection (planned): a new row is treated as raised from zero
  Caught-by (planned): `bookkeeping_raise_test.exs` - "a new row" (S4)
- [ ] 4.2 Write `verification/FR-1093/S2` and `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/raise_decided_test.exs`. Then make `mix openspec.check` resolve each raised row's change, open or archived, and require its design to name the row's file or glob. Verify S2 and S3.
  Fault-injection (planned): the check only resolves the change and never reads its design
  Caught-by (planned): `raise_decided_test.exs` - "a change that never decided it" (S3)

## 5. Counts and specs

- [ ] 5.1 Rewrite `testing/FR-053/S4` in `packages/gatehouse/test/gatehouse/source_rules_test.exs`. Then stop failing the step on a hygiene count over its row; added-line hits still fail. Verify S1 to S8.
  Fault-injection (planned): a count over its row still fails the step
  Caught-by (planned): `source_rules_test.exs` - "the ceiling only falls" (S4)
- [ ] 5.2 Rewrite `verification/FR-071/S1` to `S3` in `packages/gatehouse_openspec/test/gatehouse/open_spec/spec_bytes_test.exs` and delete the `S4` rounding test that `pay-down-the-ratchet-rows` added. Then read one spec cap from the gate configuration and no per-spec rows. Verify S1 to S3.
  Fault-injection (planned): the check still reads `openspec/specs/bytes.ceiling` when the file is present
  Caught-by (planned): `spec_bytes_test.exs` - "write only lowers" (S3)

## 6. Migration and coordination

- [ ] 6.1 If `split-the-testing-capability` has archived, move the `testing/FR-059` delta to `specs/gates/spec.md` and rerun `openspec validate budget-the-ratchets-with-headroom --strict`.
  {no-behavior: delta placement}
- [ ] 6.2 (person) In `.gatehouse.exs`, declare `band:` for each budget kind, the violation-count kinds, `tier: :hot` for `CLAUDE.md` and `AGENTS.md`, the cold doc globs and the spec cap per owner decision 1; delete `openspec/specs/bytes.ceiling`. Verify `mix gatehouse.limits` lists every kind with its band.
  {no-behavior: configuration of a protected path}
- [ ] 6.3 Rewrite the Lagrange budget rows as the design's migration table says, in one commit holding only row files, and delete `docs/agents/rules.count`. Verify `mix docs.rules` on `main` with no base prints only `gates.md` and `measurements.md`.
  {no-behavior: row data}
- [ ] 6.4 Run the same migration in Axonn and in Reelsberry, one commit each, attended. Verify each product's `mix precommit`.
  {no-behavior: row data}
- [ ] 6.5 Per owner decision 2, cut `bring-the-agent-docs-under-their-ceilings` to tasks 1.x, 2.1 and 2.5, saying in its tasks why the rest went.
  {no-behavior: planning}
- [ ] 6.6 Replace the agent-doc text that tells agents to lower or raise rows by hand with one line pointing at `mix gatehouse.limits`, keeping each touched doc smaller than before. Verify `mix docs.rules`.
  {no-behavior: docs}

## 7. Measure and gate

- [ ] 7.1 Two weeks after task 6.3, measure the proposal's metric: ratchet tool calls a week in lanes whose task is not ratchet work (lane transcripts), commits touching only ratchet files (git log), and gate runs carrying a limit warning (`Gatehouse.Catches` ledger). Record each with `MEASURED <date>` in `docs/measurements/2026.md` and in this design's "What the new model saves".
  {no-behavior: measurement only}
- [ ] 7.2 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate budget-the-ratchets-with-headroom --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
