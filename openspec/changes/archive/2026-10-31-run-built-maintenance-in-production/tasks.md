## 1. Log lines

- [x] 1.1 One info line at the end of each pass in `Lagrange.Hosting.ReapStorage` and `CompactRunHistoryWorker`; event count on the compaction telemetry. Oracle: FR-092 S1 and S2.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/reap_storage.ex -- counted `outstanding` before the reclaim
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/reap_pass_log_test.exs -- "a reclaim pass logs what it found and reclaimed"
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/workers/compact_run_history_worker.ex -- reported 0 events per run
  Caught-by: packages/lagrange_engine/test/lagrange/engine/compaction_pass_log_test.exs -- "a compaction pass logs what it archived"
