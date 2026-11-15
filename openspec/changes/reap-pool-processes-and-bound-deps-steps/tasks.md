## 1. Reap pool-user processes on stop

- [ ] 1.1 Write `coding-loop/FR-475/S1`, `S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/pool_reap_test.exs` against stub `sudo` and `lagrange-as` scripts and real child processes carrying the tag; red while no reap exists. Then add `Lagrange.Loop.PoolReap`, the tag `LAGRANGE_LOOP_RUN` in `Lagrange.Loop.Agent.Cli`'s environment and `mix lagrange.loop reap --loop RUN` by design D1. Verify `cd packages/lagrange_loop && mix test test/lagrange/loop/pool_reap_test.exs test/lagrange/loop/accounts_test.exs`.
- [ ] 1.2 Write `coding-loop/FR-475/S1` as seen from the unit in `packages/lagrange_loop/test/lagrange/loop/watch_unit_test.exs`: the `systemd-run` call carries `-p ExecStopPost=` the reap command. Then add the property to `Lagrange.Loop.Watch.unit/4`. Verify `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_unit_test.exs test/lagrange/loop/watch_slice_test.exs`.
- [ ] 1.3 Write `coding-loop/FR-475/S4` in `packages/lagrange_host/test/lagrange_as_test.exs` and `packages/lagrange_host/test/loop_host_pool_test.exs`: the rendered helper and the pool sudoers entry equal their current text. Verify `cd packages/lagrange_host && mix test test/lagrange_as_test.exs test/loop_host_pool_test.exs`.

## 2. Bound the fetching steps

- [ ] 2.1 Write `platform/FR-270/S1` to `S3` first in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_deadline_test.exs` with a stub `mix` that sleeps and a stub git that asks for a username; red while `step/4` has no deadline. Then add the deadline, `--step-timeout` and the git environment to `Mix.Tasks.Lagrange.Upgrade` by design D3. Verify `cd packages/lagrange_gen && mix test test/mix/tasks`.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate reap-pool-processes-and-bound-deps-steps --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
