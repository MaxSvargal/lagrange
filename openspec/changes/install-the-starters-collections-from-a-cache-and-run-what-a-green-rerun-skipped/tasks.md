## 1. Collections cache (target: 0 Galaxy downloads per starter check with an unchanged requirements file)

- [ ] 1.1 Test first: `testing/FR-1599/S1` and `S2` in `packages/lagrange_host/test/lagrange_host/tools_cache_test.exs`, with a scratch cache dir and an install stub that counts calls. S1 is red on the base, which installs into each fresh tree. Then key the install on the requirements hash in the user cache and link `.collections` to it in `packages/lagrange_host/lib/lagrange_host/tools.ex` (design D1). Verify: `cd packages/lagrange_host && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange_host/tools_cache_test.exs --max-cases 2` green. Oracle: a stamp kept in the tree only calls the stub in S1. {tier: standard}
  Fault-injection: `packages/lagrange_host/lib/lagrange_host/tools.ex` -- read the stamp from the tree instead of the cache; S1 calls the stub.
  Caught-by: `packages/lagrange_host/test/lagrange_host/tools_cache_test.exs` (`testing/FR-1599/S1`).

## 2. Unskip after a green rerun, environment on 0 failed (target: 0 gate runs red with 0 failed steps)

- [ ] 2.1 Test first: `testing/FR-1600/S1`, `S2` and `testing/FR-1601/S1` in `packages/gatehouse/test/gatehouse/gates_rerun_unblock_test.exs`, with stub steps and a stub load reading over the ceiling for the first run of A. S1 and FR-1601/S1 are red on the base. Then reschedule the steps blocked only by a passed rerun (design D2) and exit 75 on no failed step (D3) in `packages/gatehouse/lib/gatehouse/gates.ex`. Verify: `cd packages/gatehouse && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/gatehouse/gates_rerun_unblock_test.exs --max-cases 2` green. Oracle: the base reports B skipped in S1. {tier: standard}
  Fault-injection: `packages/gatehouse/lib/gatehouse/gates.ex` -- unblock every blocked step after any rerun; S2 runs B behind the real red C.
  Caught-by: `packages/gatehouse/test/gatehouse/gates_rerun_unblock_test.exs` (`testing/FR-1600/S2`).
  Fault-injection: `packages/gatehouse/lib/gatehouse/gates.ex` -- count blocked results as failed in the raise test; FR-1601/S1 raises.
  Caught-by: `packages/gatehouse/test/gatehouse/gates_rerun_unblock_test.exs` (`testing/FR-1601/S1`).

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate install-the-starters-collections-from-a-cache-and-run-what-a-green-rerun-skipped --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
