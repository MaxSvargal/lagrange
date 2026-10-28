## 1. Queue

- [x] 1.1 Declare `maintenance: 1`, drop `hosting_reconcile`, move the four workers. Verify: tests keyed `platform/FR-071/S1`, `S2`; oracle: started queues and job start order.
  - Decided 2026-10-29: S1 is graded over `AshOban.config/2` of `oban_config/2` with no product queues (`lagrange_model_access/test/lagrange/model_access/maintenance_queue_test.exs`), so the AshOban scheduled sweeps count too; S2 and S3 run a real Oban instance in `lagrange_platform/test/lagrange/platform/maintenance_queue_test.exs`.
  - Fault injection: the accounts expiry worker back on `hosting_reconcile` turns S2 and S3 red.
- [x] 1.3 The four workers' uniqueness does not count a job on another queue. Verify: test keyed `platform/FR-071/S3`; oracle: a `maintenance` job completes.
  - Decided 2026-10-29: no code change. Oban's default unique `fields:` are `[:args, :queue, :worker]`, and neither AshOban's scheduled-action workers nor the passkey workers override them, so a stranded job on another queue never conflicts; S3 asserts both kinds.
- [x] 1.2 README and `RunReconcileWorker` moduledoc name `maintenance`. Verify: `git grep hosting_reconcile -- packages` is empty. {no-behavior: docs}
  - Decided 2026-10-29: the two test files above still name `hosting_reconcile`, because the scenarios they grade do; `git grep hosting_reconcile -- packages ':!packages/*/test/**'` is empty.
