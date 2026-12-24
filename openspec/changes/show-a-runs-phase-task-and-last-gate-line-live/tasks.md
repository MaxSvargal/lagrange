## 1. Live progress (`coding-loop/FR-2036`)

- [ ] 1.1 Write `coding-loop/FR-2036/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/status_progress_test.exs` with fixture loop records, a fixture check command and an injected clock; S1 and S2 are red on the base, where the log is written after the check ends. Then write the check's log as it runs in `packages/lagrange_loop/lib/lagrange/loop/gate.ex`, record `check_started` in `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, and add the fields to `packages/lagrange_loop/lib/lagrange/loop/status.ex` and `--progress` to `packages/lagrange_loop/lib/lagrange/loop/follow.ex`. Oracle: the `status --json` row, the log contents mid-check and the printed lines. Fault-injection plan: write the log at the end again (caught by S2); print every check line (caught by S3). {tokens: 55000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/status_progress_test.exs` green on 178; S1 to S3 pass.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate show-a-runs-phase-task-and-last-gate-line-live --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
