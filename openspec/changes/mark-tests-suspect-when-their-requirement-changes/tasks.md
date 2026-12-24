## 1. Suspects

- [ ] 1.1 Write `verification/FR-9109/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/suspects_test.exs`, on a tmp git repository with a living spec, its lock, an open change's delta and two tests, built like the fixtures of `obligation_lock_test.exs`; red on the base (the task does not exist). Then add `Gatehouse.OpenSpec.Suspects` with design D1 and D2 and `mix gatehouse.openspec.suspects`. {tokens: 50000} {tier: standard}
  Fault-injection plan: compare with the living spec only, not the deltas at C; S2 prints a line and fails. Second: read only scenario keys; S3 misses `b_test.exs` and fails.
  Oracle: S1 asserts the exact line with the moving commit's sha, so a rule that compares file dates or names the wrong commit fails; S2 is the archive shape measured in design Evidence.
  Verify: `mix test test/gatehouse/open_spec/suspects_test.exs test/gatehouse/open_spec/obligation_lock_test.exs` in packages/gatehouse_openspec; then MEASURED on this tree, `mix gatehouse.openspec.suspects` lists which of the six rows of design Evidence stay suspect, `deployment/FR-093/S3` not among them, recorded in `docs/agents/measurements.md`.

## 2. The diff check and confirmations

- [ ] 2.1 After 1.1, write `verification/FR-9110/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/suspects_gate_test.exs` on the fixture of 1.1 as a branch; red after 1.1 (no check fails). Then add the `for_diff` check of design D3, the `confirmed:` setting, `mix gatehouse.openspec.confirm` and `openspec/confirmed.tsv` with `merge=union` (D4), and two rows in the orchestrator skill's `references/tools.md`. {tokens: 45000} {tier: standard}
  Fault-injection plan: accept a row whatever its digest; S3 passes and fails. Second: accept an empty reason; a case in S2's file with `""` passes and fails.
  Oracle: S2 reads the row's digest from the lock the fixture wrote, not from the task's output, so a task that writes a made-up digest fails; S1 asserts both ways out are named.
  Verify: `mix test test/gatehouse/open_spec/suspects_gate_test.exs` in packages/gatehouse_openspec; S1 to S3 red after 1.1 alone.

## 3. Gates

- [ ] 3.1 Run `openspec validate mark-tests-suspect-when-their-requirement-changes --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify each exits 0 for this change. {no-behavior: gate runs} {tokens: 5000} {tier: standard}
