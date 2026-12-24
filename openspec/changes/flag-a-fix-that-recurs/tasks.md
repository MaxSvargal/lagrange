## 1. The count and the postmortem rule (`verification/FR-1602`)

- [ ] 1.1 Write `verification/FR-1602/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/recur_test.exs` over a fixture openspec tree with set `created:` dates; S1 is red on the base, which counts nothing. Then add the counting module (design D4), the `mix gatehouse.openspec.recur` task, the finding in `mix openspec.check`, and the notice in `Gatehouse.OpenSpec.Approve`. {tokens: 50000} {tier: standard}
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex -- refuse the approval on the finding; S3 fails.
  Fault-injection plan: the counting module -- count by the change's directory mtime instead of `created:`; S1's dates are set in `.openspec.yaml` only, so S1 fails.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/recur_test.exs` green on the 178 lane gate.

## 2. The health pass finding (`coding-loop/FR-1905`)

- [ ] 2.1 After 1.1, write `coding-loop/FR-1905/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/health_pass_recur_test.exs` over a fixture checkout and a real fixture git repository with dated merges; S1 and S2 are red on the base. Then add the check to `Lagrange.Loop.HealthPass.findings/1` with limits `recur_changes: 3`, `recur_hotfixes: 2`, `recur_days: 14`. {after: 1.1} {tokens: 40000} {tier: standard}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- count every merge touching the file, gated or not; S2 names three merges and fails.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- resolve on any change with a postmortem whatever its status; S3 with a draft postmortem resolves and fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/health_pass_recur_test.exs` green on the 178 lane gate.

## 3. Gates and the probe

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate flag-a-fix-that-recurs --strict` and the 178 lane gate's precommit and `affected`. Verify each exits 0. {after: 2.1} {tokens: 10000} {tier: standard}
- [ ] 3.2 {probe} {no-behavior: a measurement} After landing, run the probe of the proposal's `## Metric` on the loops host and write the `Probe-result:` note here. Verify: dated after the newest commit of this change, `exit 0`. {after: 3.1} {tokens: 3000} {tier: standard}
