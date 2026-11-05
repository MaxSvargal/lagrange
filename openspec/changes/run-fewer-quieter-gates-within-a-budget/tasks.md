## 1. Budget and quiet output

- [ ] 1.1 Write `packages/gatehouse/test/gatehouse/gates_budget_test.exs` first for `testing/FR-1029/S1` and `S2`. Verify red.
- [ ] 1.2 Add `budget:` to the gate configuration and the count to `mix gates.check` by D1, with the budget set to today's count. Verify 1.1.
- [ ] 1.3 Write `test/gatehouse/quiet_output_test.exs` for `testing/FR-1030/S1` and `S2` first. Verify red: S1's output holds the finding.
- [ ] 1.4 Print only changes by D3 and write the full log per step. Verify 1.3 and record a passing precommit's output bytes as `MEASURED`. Oracle: printing nothing for every `warned` step passes S1 and must still fail S2, so S2 asserts the format failure is printed.

## 2. Fold steps

- [ ] 2.1 Print the 56-day catch ledger with `mix gatehouse.report` and record the moves in `design.md` D2. Verify the list reaches 30 or fewer steps.
- [ ] 2.2 Move the zero-catch steps to the nightly digest and merge the rest by D2, lowering the budget with each move. Verify `mix precommit` and that each merged step still fails its own fixture.

## 3. Credo

- [ ] 3.1 Add Credo, and write `test/gatehouse/credo/test_hygiene_check_test.exs` and `complexity_check_test.exs` first for `testing/FR-1031/S1` and `S2`, reusing the old rules' fixtures. Verify red.
- [ ] 3.2 Port each source rule, the complexity limits and the doc rules to Credo checks by D4, one commit per rule, deleting the old module when its fixtures pass under Credo. Verify the fixtures and the `credo` step; record gatehouse `lib` lines as `MEASURED`.

## 4. Preset and rules

- [ ] 4.1 Write `test/gatehouse/preset_test.exs` for `testing/FR-1032/S1` and `S2` first. Verify red.
- [ ] 4.2 Write `Gatehouse.Preset` by D5 and move Reelsberry's `.gatehouse.exs` to it. Verify 4.1 and Reelsberry's `mix precommit`.
- [ ] 4.3 Turn each `(unenforced)` paragraph into a Credo check or delete it, and lower `docs/agents/unenforced-rules.ceiling` to 0. Verify `mix docs.rules`.
- [ ] 4.4 Run `mix precommit`, `mix openspec.check` and `openspec validate run-fewer-quieter-gates-within-a-budget --strict`.
