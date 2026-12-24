## 1. The start queue (`coding-loop/FR-2035`)

- [ ] 1.1 Write `coding-loop/FR-2035/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/start_queue_test.exs` with a fixture lock directory held by a spawned OS process and an injected starter; S1 is red on the base, where `run` blocks. Then add the queue check for `run` and `resume` before `BuildLock.report/3` in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`, the queue and drainer in `packages/lagrange_loop/lib/lagrange/loop/start_queue.ex`, and the queued starts in `packages/lagrange_loop/lib/lagrange/loop/status.ex`. Oracle: the queue file, the starter's call order and the events. Fault-injection plan: start entries newest first (caught by S2); skip the duplicate check (caught by S3); queue when the lock is free (caught by S4). {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/start_queue_test.exs` green on 178; S1 to S4 pass.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate queue-a-run-start-behind-the-build-lock --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
