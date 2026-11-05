## 1. Own environment

- [x] 1.1 Write `packages/gatehouse_openspec/test/claude_plugin/contract_guard_test.exs` and `session_mismatch_test.exs` first for `testing/FR-1035/S1` and `S2`, feeding hook JSON to the scripts. Verify red.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/contract-guard.sh -- the path pattern matched only `proposed/contract.yaml`
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/contract_guard_test.exs -- "testing/FR-1035/S1 a Write of a change's contract.yaml is refused naming the SCR template"
  Red before 1.2: 9 of 11 failed, the contract guard tests reading no `.claude/settings.json` and S2 reading no start context.
- [x] 1.2 Add Lagrange's `.claude/settings.json`, the contract guard script and the mismatch message by D4. Verify 1.1.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- the repository comparison replaced by a test that never holds, so no mismatch is named
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/session_mismatch_test.exs -- "testing/FR-1035/S2 another repository's session names both paths and the inactive hooks"
  Two checkouts are one repository when `git rev-parse --git-common-dir` agrees, so a lane worktree of the session's own project is told nothing (`testing/FR-1003`'s fixtures run that way).

## 2. Hand-back

- [ ] 2.1 Write `packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs` first for `testing/FR-1034/S1` to `S3` with fixture repositories. Verify red.
- [ ] 2.2 Write `mix gatehouse.handback` by D2 and name it in `docs/agents/gates.md` T4. Verify 2.1. Oracle: merging in the lane's own worktree passes S2's exit code and fails its "unchanged" assertion.
- [ ] 2.3 Write `packages/gatehouse_openspec/test/gatehouse/open_spec/renumber_test.exs` for `verification/FR-1031/S1` and `S2` first, then renumber drafts by D3 inside the hand-back. Verify both.

## 3. Background gate

- [ ] 3.1 Write `packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs` for `testing/FR-1033/S1` to `S4` first. Verify red: S1's commit waits for the gate.
- [ ] 3.2 Split the precommit hook by D1, keeping `readonly`, `test_integrity` and the contract guard in front with `GATEHOUSE_ACTOR`, skipping the background part under `GATEHOUSE_LOOP`, and writing the verdict record keyed by tree hash. Verify 3.1, and record foreground gate time per lane-hour for the next wave as `MEASURED`.

## 4. Brief

- [ ] 4.1 Write `packages/gatehouse/test/gatehouse/brief_change_test.exs` for `testing/FR-1036/S1` first, then add `--change` by D5. Verify it, and record the brief's bytes for one open change as `MEASURED`.
- [ ] 4.2 Run `mix precommit`, `mix openspec.check` and `openspec validate hand-back-a-lane-after-a-trial-merge --strict`.
