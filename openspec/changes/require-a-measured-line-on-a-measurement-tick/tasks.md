## 1. The rule (`verification/FR-1578`)

- [ ] 1.1 Write `verification/FR-1578/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_measured_test.exs` over fixture commits; S1 is red on the base. Then add the rule to `Gatehouse.OpenSpec.TaskLedger`. Fault-injection plan: accept any added line (caught by S1 with a non-MEASURED line); judge the whole file instead of the commit's diff (caught by S3); skip the design-edit rule (caught by a fourth case in the same file). {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/gatehouse/open_spec/task_ledger_measured_test.exs` green (run on the check host).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate require-a-measured-line-on-a-measurement-tick --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
