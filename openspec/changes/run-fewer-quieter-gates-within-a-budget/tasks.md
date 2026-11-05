## 1. Budget and quiet output

- [ ] 1.1 Write `packages/gatehouse/test/gatehouse/gates_budget_test.exs` first for `testing/FR-1047/S1` and `S2`. Verify red.
- [ ] 1.2 Add `budget:` to the gate configuration and the count to `mix gates.check` by D1. The budget is today's step count, plus the steps open in lanes (`pubsub_check` and `signal_listeners` from `route-effects-by-commit-point`, `readonly` and `test_integrity` from `grade-what-an-agent-changed`), plus a stated headroom; record the sum in `design.md` D1. Verify 1.1.
- [ ] 1.3 Write `test/gatehouse/quiet_output_test.exs` for `testing/FR-1048/S1`, `S2` and `S3` first. Verify red: S1's output holds the finding.
- [ ] 1.4 Print only changes by D3 and write the full log per step. Verify 1.3 and record a passing precommit's output bytes as `MEASURED`. Oracle: printing nothing for every `warned` step passes S1 and must still fail S2, so S2 asserts the format failure is printed; S3 checks that `--json` still prints every finding.

## 2. Fold steps

- [ ] 2.1 Print the 56-day catch ledger with `mix gatehouse.report` and record the moves in `design.md` D2: only precommit steps with zero catches and no `guards:` move, to `prepush`; add `guards:` to the obligation lock, `ash_codegen`, `canary` and `openspec.check` first. Verify the list reaches the budget.
- [ ] 2.2 Move the zero-catch precommit steps to `prepush` and merge the rest by D2, lowering the budget with each move. Verify `mix precommit` and that each merged step still fails its own fixture.

## 3. Credo

- [ ] 3.1 Add Credo, and write `test/gatehouse/credo/ash_way_check_test.exs` and `complexity_check_test.exs` first for `testing/FR-1031/S1` and `S2`, reusing the old rules' fixtures, and a `source_rules` test for `S3`. Verify red for S1 and S2.
- [ ] 3.2 Port each per-file Elixir AST source rule and the complexity limits to Credo checks by D4, one commit per rule, deleting the old module when its fixtures pass under Credo. Shell, Markdown doc, diff-scoped and base-ref rules stay `Gatehouse.SourceRules` modules, and the extension point stays public for products. Verify the fixtures and the `credo` step; record gatehouse `lib` lines as `MEASURED`.

## 4. Preset and rules

- [ ] 4.1 Write `test/gatehouse/preset_test.exs` for `testing/FR-1032/S1` and `S2` first. Verify red.
- [ ] 4.2 Write `Gatehouse.Preset` by D5 and move Reelsberry's `.gatehouse.exs` to it. Verify 4.1 and Reelsberry's `mix precommit`.
- [ ] 4.3 List each `(unenforced)` paragraph in `design.md` with its fate and an owner (the change or person who decides it). Turn a paragraph into a check, or delete it only when the list names its owner; a paragraph with no owner stays and keeps its tag. Lower `docs/agents/unenforced-rules.ceiling` by what was handled. Verify `mix docs.rules`.
- [ ] 4.4 Run `mix precommit`, `mix openspec.check` and `openspec validate run-fewer-quieter-gates-within-a-budget --strict`.
