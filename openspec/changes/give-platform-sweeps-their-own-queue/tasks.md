## 1. Queue

- [ ] 1.1 Declare `maintenance: 1`, drop `hosting_reconcile`, move the four workers. Verify: tests keyed `platform/FR-071/S1`, `S2`; oracle: started queues and job start order.
- [ ] 1.3 The four workers' uniqueness does not count a job on another queue. Verify: test keyed `platform/FR-071/S3`; oracle: a `maintenance` job completes.
- [ ] 1.2 README and `RunReconcileWorker` moduledoc name `maintenance`. Verify: `git grep hosting_reconcile -- packages` is empty. {no-behavior: docs}
