## 1. The report reads what ran (`testing/FR-1752`)

- [ ] 1.1 Write `testing/FR-1752/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/serial_report_test.exs`, driving the step's call with a selection of two files and lanes that started one (S1) or none (S2); S1 is red on the base, which prints the 92 s row. Then pass the started lanes' test files in place of `selection.tests` at `packages/gatehouse/lib/gatehouse/tests/lanes.ex:875` (design D1). Verify: `cd packages/gatehouse && mix test test/gatehouse/tests/serial_report_test.exs` passes, and `testing/FR-1245/S1` to `S3` still pass. Fault-injection: pass `selection.tests` again. Caught-by: S1 fails with two rows. {tokens: 25000} {tier: standard}
- [ ] 1.2 {no-behavior: measurement} After 1.1 reaches main, read the `affected` section of the next two prepush logs that skip files on their inputs. Verify every file in the serial report appears in a `mix test` line of the same step, and record the check with `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 6000} {tier: standard}

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate rank-the-serial-work-of-the-files-a-step-ran --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
