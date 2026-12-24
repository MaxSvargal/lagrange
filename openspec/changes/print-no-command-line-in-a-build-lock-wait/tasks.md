## 1. The wait line prints no argument

- [ ] 1.1 Test first: `coding-loop/FR-1610/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/cli_build_lock_test.exs`, with a holder started with a marker argument; update the old expectation of the command line. Then read the holder with `ps -o comm=` and print the new line (`packages/lagrange_loop/lib/lagrange/loop/build_lock.ex`). Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/cli_build_lock_test.exs --max-cases 2` green. Oracle: the output holds the pid and not the marker. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/build_lock.ex` -- read `ps -o command=` again; S1 sees the marker.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/cli_build_lock_test.exs` (`coding-loop/FR-1610/S1`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/build_lock.ex` -- drop the pid from the line; S2 misses the holder.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/cli_build_lock_test.exs` (`coding-loop/FR-1610/S2`).

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate print-no-command-line-in-a-build-lock-wait --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
