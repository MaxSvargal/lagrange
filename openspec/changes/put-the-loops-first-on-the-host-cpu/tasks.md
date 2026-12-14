## 1. The watch builds with its own mix (`coding-loop/FR-2358`)

- [ ] 1.1 `Lagrange.Loop.ProductBuild.ensure/2` and the compile of `Lagrange.Loop.CodeFollow.tick/4` run the `mix` of `Lagrange.Loop.ServiceUnit.mix/1` (option `:elixir_lib`), and a missing toolchain is a build that exited 127 naming the directory. {tokens: 10000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/product_build.ex -- run `System.cmd("mix", ...)` again; and in packages/lagrange_loop/lib/lagrange/loop/code_follow.ex take the first `mix` on `:path` again.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_build_mix_test.exs -- `coding-loop/FR-2358/S1`: the boot build test got `:held` for `:ok`, the code follow test read `wrapper compile` for `toolchain compile`.
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/watch_build_mix_test.exs,packages/lagrange_loop/test/lagrange/loop/product_build_test.exs,packages/lagrange_loop/test/lagrange/loop/code_follow_test.exs,packages/lagrange_loop/test/lagrange/loop/status_checkout_lag_test.exs --wait 1800`: 17 passed.

## 2. The loops first on the CPU (`deployment/FR-2630`)

- [ ] 2.1 The loop_host role writes `loop.slice` (`lagrange_loop_watch_cpu_weight`, 5000) and the owner's system slice drop-in (`lagrange_loop_owner_cpu_weight`, 1000, under `lagrange_loop_slice_units`) in `tasks/slices.yml`, reloading the system manager when it changes. {tokens: 10000} {tier: standard}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/templates/loop.slice.j2 -- `CPUWeight=100`.
  Caught-by plan: packages/lagrange_host/test/loop_host_loop_slice_test.exs -- `deployment/FR-2630/S1` (loop.slice is not above heavy.slice).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_loop_slice_test.exs test/loop_host_heavy_slice_test.exs test/loop_host_runs_slice_test.exs --include local_play`.
- [ ] 2.2 `tasks/repo.yml` writes each loop unit's `10-loop-slice.conf` with `Slice=loop.slice` and restarts a running unit whose drop-in changed. {tokens: 8000} {tier: standard}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml -- drop `lagrange_repo_unit_slice is changed` from the restart.
  Caught-by plan: packages/lagrange_host/test/loop_host_unit_slice_test.exs -- `deployment/FR-2630/S2` (a hand edit restores and restarts once).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_unit_slice_test.exs test/loop_host_unit_dropin_test.exs --include local_play`.

## 3. Gates and measurement

- [ ] 3.1 Run `openspec validate put-the-loops-first-on-the-host-cpu --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`. Verify each exits 0. {after: 2.2} {no-behavior: gate runs} {tokens: 4000} {tier: gate}
- [ ] 3.2 {needs: host 178} After 178 converges, read `systemctl show -p CPUWeight user-1000.slice`, `systemctl --user show -p CPUWeight loop.slice` and `-p Slice` of each `lagrange-loop-*.service` as `gate`, and record MEASURED in proposal.md with the seconds of a loop's boot build at load over the cores. {after: 3.1} {no-behavior: a measurement} {tokens: 4000} {tier: mechanical}
