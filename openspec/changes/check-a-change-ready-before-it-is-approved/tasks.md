## 1. The report

- [ ] 1.1 Write `verification/FR-9123/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/ready_report_test.exs` with fixture changes under a tmp root; S2 is red on the base, where nothing reads coverage. Then add `Gatehouse.OpenSpec.Ready.report/3`, the coverage rule and `--fix`, and the task `mix openspec.ready` in `packages/gatehouse_openspec/lib/mix/tasks/openspec.ready.ex`. Fault-injection plan: count a scenario as proved by its mention in task prose instead of `proves` (caught by S2); fail the run on a `base:` finding (caught by S4). {tokens: 60000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/ready_report_test.exs test/gatehouse/open_spec/ready_test.exs` green.

## 2. The refusal

- [ ] 2.1 {after: 1.1} Write `verification/FR-9124/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_ready_test.exs`; S1 is red on the base, which approves both. Then make `Gatehouse.OpenSpec.Approve` refuse on the report's errors with `approve.not_ready`. Fault-injection plan: refuse on a note (caught by S2); refuse the whole batch (caught by S1). {tokens: 35000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/approve_ready_test.exs test/gatehouse/open_spec/approve_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 {no-behavior: a measurement} After 2.1, run `mix openspec.ready` over every draft of this repository and record how many would be refused and by which check as `MEASURED <date>` in `docs/agents/measurements.md`. Verify: the figures and the command are written there. {tokens: 15000}
- [ ] 3.2 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate check-a-change-ready-before-it-is-approved --strict`. Verify each exits 0. {tokens: 10000}
