## 1. The rules

- [ ] 1.1 Find where a record's workspace lives on the host (`world.target_workspace` of the publish) and which record states and publish-run states mean "in use"; write the answer as a comment-free note in this task's tick line. Verify the rules of 1.2 name only fields the record and the run resources declare. {no-behavior: reading; no logic} {tokens: 8000} {tier: standard}
- [ ] 1.2 After 1.1, write `sandbox/FR-1587/S1` to `S4`, `sandbox/FR-1588/S1`, `S2` and `sandbox/FR-1589/S1` first in `packages/lagrange_hosting/test/lagrange/hosting/workers/workspace_sweep_worker_test.exs`, as pure functions over fixtures (workspace listing, record, project, clock, config); red on the base, where no module exists. Then add `Lagrange.Hosting.WorkspaceSweep` with the three rule functions and the allow-list check of design D1 to D4. Verify the new test file. Oracle: the list of paths a rule returns for the fixture; a rule that returns the serving slot's `_build` fails S1. {tokens: 40000} {tier: standard}
  Fault-injection plan: compare `serving file age >= days` with `<=`; S2 fails on the removed spare build.

## 2. The worker

- [ ] 2.1 After 1.2, write `sandbox/FR-1589/S2` and `S3` first in the same test file, with a temp tree, a scripted clock and `ExUnit.CaptureLog`; red while no worker runs a pass. Then add `Lagrange.Hosting.Workers.WorkspaceSweepWorker` (queue `hosting_reconcile`, unique, `max_per_pass`), the `Config` keys of design D5, the per-rule log line, a cron entry in the hosting extension's job list, and the usage-rules line in `packages/lagrange_hosting/usage-rules/api.md`. Verify S2, S3 and the extension's job-list test. Oracle: what remains on disk after the pass and the captured log line. {tokens: 40000} {tier: standard}
  Fault-injection plan: drop the publish-running skip; S2 fails on the removed build.
- [ ] 2.2 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate sweep-idle-slots-and-workspaces --strict`. Verify each exits 0. {tokens: 5000} {tier: standard}

## 3. Production

- [ ] 3.1 {orchestrator: after the next deploy of a product on host 130, read the first pass's log line and the disk} Verify the log names the bytes freed and the free space rose. {no-behavior: reading the deployed host} {tokens: 3000} {tier: standard}
