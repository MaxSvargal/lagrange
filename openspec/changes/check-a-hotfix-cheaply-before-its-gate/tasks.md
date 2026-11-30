## 1. The precommit before the selected tests

- [ ] 1.1 After `gate-a-hotfix-on-its-precommit-and-alert-a-red-main` task 1.1 builds `hotfix_gate`, write `deployment/FR-1932/S1` to `S3` first in `packages/lagrange_host/test/loop_host_trainq_hotfix_precommit_test.exs`, with the sandbox repository and the stub gate of `loop_host_trainq_test.exs`, the stub recording each call's arguments and answering by gate name; S1 red on that base (the first call is `step:affected`). Then make the hotfix check call `hotfix_gate` with `precommit` first and go on only on exit 0 (design D1), and log the red with `red_steps` (D2). {tokens: 30000}
  Fault-injection plan: start `step:affected` whatever the precommit answered; S1 records two calls and fails. Second: skip the precommit after a 75; S3 counts one `precommit` call and fails.
  Oracle: S1 asserts the exact call list (one call) and the exact step name in the red line, so a check that runs both gates or logs no step fails; S2 asserts the order of three calls.
  Verify: `mix test test/loop_host_trainq_hotfix_precommit_test.exs test/loop_host_trainq_test.exs` in packages/lagrange_host; the scenarios of `deployment/FR-1683` stay green except the call list of its S1, which gains the leading `precommit` call.
- [ ] 1.2 MEASURE on the check host three `lagrange-lane-gate lagrange precommit --wait --commit=SHA` runs of a one-package diff (read only, no other load added) and record the seconds as `MEASURED <date>` in `docs/agents/measurements.md`, beside the `step:affected` seconds of the same trees from their logs. Verify: the row exists and names both figures. {no-behavior: measurement} {tokens: 8000}

## 2. Gates

- [ ] 2.1 Run `openspec validate check-a-hotfix-cheaply-before-its-gate --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify each exits 0 for this change. {no-behavior: gate runs} {tokens: 5000}
