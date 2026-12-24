## 1. Queue verbs, admission order and load wait (`coding-loop/FR-1591` to `FR-1593`)

- [x] 1.1 Write `coding-loop/FR-1591/S1` to `S3`, `coding-loop/FR-1592/S1` and `S2` and `coding-loop/FR-1593/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/train_queue_verbs_test.exs`; the verb and order scenarios are red on the base. Then add the `stopped` outcome, the two verbs, the admission order and the admission query. Fault-injection plan: record a stop as red (caught by 1591/S1); leave the old entry on requeue (caught by 1591/S2); skip the duplicate check (caught by 1591/S3); order by arrival (caught by 1592/S1); never let a precommit go first (caught by 1592/S2); keep the own load rule (caught by 1593/S1 and S2). {tokens: 60000}
  Tests in packages/lagrange_host/test/loop_host_train_queue_verbs_test.exs: the scripts and their sandbox live in lagrange_host, which lagrange_loop does not depend on. Not run in the lane (operator mode); 1591 tests carry :flock and run on Linux.
  Fault-injection: STOPPED logged as RED; requeue leaves the flight entry; twin_of skipped; queued_runs by arrival; aged precommit not ranked first; capacity_ok on the old vm ceiling.
  Caught-by: 1591/S1; 1591/S2; 1591/S3; 1592/S1; 1592/S2; 1593/S1 and S2.
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH=../../deps mix test test/lagrange/loop/train_queue_verbs_test.exs` green (on the check host).
- [ ] 1.2 {no-behavior: measurement} Count false `HELD-RED` lines and duplicate entries in the queue records of the last 7 days before the change and after it. Verify the report lists both numbers with the host and the dates. {tokens: 8000} {tier: standard}

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate drop-and-requeue-a-train-entry-and-admit-trains-first --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
