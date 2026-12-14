## 1. One guard run (`testing/FR-2170`)

- [ ] 1.1 `mix gatehouse.step NAME,NAME...` runs each step in one VM (`Gatehouse.StepRun.main/2`); write `testing/FR-2170/S1` in `packages/gatehouse/test/gatehouse/step_run_guards_test.exs` over four fixture lane trees (clean, a `readonly:` edit, a dropped assertion, both). Fault-injection plan: (1) return the first step's status only; (2) skip the steps after the first. {tokens: 20000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse/test/gatehouse/step_run_guards_test.exs,packages/gatehouse/test/gatehouse/step_run_test.exs --wait 1800` green.
- [ ] 1.2 The `pre-commit` hook and the plugin's `precommit.sh` run `mix gatehouse.step readonly,test_integrity` once and name each blocked guard; write `testing/FR-2170/S2` in `packages/gatehouse_openspec/test/claude_plugin/lane_commit_test.exs` and move the stubs of `githooks_pre_commit_test.exs`, `background_gate_test.exs` and `claude_plugin_test.exs` to the one call. {after: 1.1} {tokens: 20000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse_openspec/test/claude_plugin/lane_commit_test.exs,packages/gatehouse_openspec/test/claude_plugin_test.exs,packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs --wait 1800` green, and `githooks_pre_commit_test.exs` alone.

## 2. No parent VM (`testing/FR-2171`)

- [ ] 2.1 `in_gate_env/4` records the environment it re-runs in and checks a guessed start against `cli/0`; the hook starts the guards with the record. Write `testing/FR-2171/S1` to `S3` in `packages/gatehouse/test/gatehouse/gates_gate_env_guess_test.exs` and `S4` in `lane_commit_test.exs`. Fault-injection plan: (1) run in place whenever the guess is set, so S3 runs a task in an environment `cli/0` does not declare; (2) keep `GATEHOUSE_GATE_ENV_GUESS` for what the run starts. {after: 1.2} {tokens: 25000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse/test/gatehouse/gates_gate_env_guess_test.exs,packages/gatehouse/test/gatehouse/gates_test.exs,packages/gatehouse_openspec/test/claude_plugin/lane_commit_test.exs --wait 1800` green.

## 3. Measure

- [ ] 3.1 On a copy of a RESHER seat clone, measure a lane commit's guards before and after (user+sys s, wall s, BEAM boots, files opened) and record them in `## Evidence` of `proposal.md`. {no-behavior: measurement} {tier: mechanical}
