## 1. Lapse and heartbeat

- [x] 1.1 Write `coding-loop/FR-344/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/claims_lapse_test.exs`; red while `lapsed?/1` requires the reader's host. Then refresh a held claim in `Claims` (the watch tick, `claim` by the holder, `task_commit`), lapse a claim past `claim_lapse` on any host except a `freeze/` holder, and open one orchestrator inbox item per lapsed claim in `Watch`. Verify the test file and `claims_test.exs`. {tokens: 60000}
  Fault-injection: the host test is kept in `lapsed?/1`, and then the freeze exemption is removed.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/claims_lapse_test.exs`.

## 2. Release in bulk

- [x] 2.1 Write `coding-loop/FR-345/S1` to `S4` first in the same file; red while `release` takes one change. Then take `CHANGE...` and `--holder NAME` in `Mix.Tasks.Lagrange.Loop` and a holder filter in `Claims`, continuing past a failure and refusing a `freeze/` claim without its exact holder. Verify the test file. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/claims.ex -- `release_all/5` stopped at the first change the remote refused, and the `freeze/` refusal was removed so `--force` dropped a freeze claim
  Caught-by: packages/lagrange_loop/test/lagrange/loop/claims_lapse_test.exs:207 -- a release the remote refuses for one change still drops the others (S4); packages/lagrange_loop/test/lagrange/loop/claims_lapse_test.exs:180 -- a freeze is dropped only by its exact holder name (S3)

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate lapse-claims-without-a-heartbeat --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
