## 1. Queue

- [ ] 1.1 Declare `maintenance: 1`, drop `hosting_reconcile`, move the four workers. Verify: tests keyed `platform/FR-071/S1`, `S2`; oracle: started queues and job start order.
- [ ] 1.2 README and `RunReconcileWorker` moduledoc name `maintenance`. Verify: `git grep hosting_reconcile -- packages` is empty. {no-behavior: docs}
