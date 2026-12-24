## 1. The preparation (`coding-loop/FR-2128`, `coding-loop/FR-2129`)

- [ ] 1.1 Write `coding-loop/FR-2129/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/prepare_on_seat_host_test.exs`; then let `Lagrange.Loop.Worktree.prepare/2` record `steps_ms` and `remote`, and `Lagrange.Loop.Prepared` report and print each step's median and the count without a mix command. {tokens: 20000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/worktree.ex:334 -- each step's wall recorded as 0.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prepare_on_seat_host_test.exs -- `coding-loop/FR-2129/S1` (`steps_ms` all 0).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/prepare_on_seat_host_test.exs` green.
- [ ] 1.2 Write `coding-loop/FR-2128/S1` and `S2` in the same file; then add `Lagrange.Loop.Worktree.seat_built?/1`, skip the steps and the ready check when it holds, and let `Lagrange.Loop.Gate` call it instead of its own copy. {tokens: 20000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/worktree.ex:316 -- `seat_built?/1` never matches `lagrange-mix`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prepare_on_seat_host_test.exs -- `coding-loop/FR-2128/S1` (the runner called four times).
  Verify: the same file, then `gate_route_compile_test.exs`, `prepared_event_test.exs`, `worktree_prepare_steps_test.exs`, `worktree_ready_test.exs`, `worktree_test.exs`, `slot_test.exs`, `slot_share_test.exs`, `offline_fetch_test.exs`, `prepare_broken_git_dep_test.exs`, `product_build_test.exs` and `platform_crash_test.exs` green.
- [x] 1.3 Write `coding-loop/FR-2128/S3` as an example table and move `S1`; then let `Lagrange.Loop.Worktree.prepare/2` on a shim host run `deps.get` alone with the toolchain's mix, offline first (`coding-loop/FR-448`), logging a failure without failing the preparation. Red on the base, where a git dependency the seed lacks is never fetched into a slot.
  Verify: on 178 through `files:` on `prepare_on_seat_host_test.exs` and `offline_fetch_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/worktree.ex -- a shim host runs no `deps.get`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prepare_on_seat_host_test.exs -- "a shim host fetches a dependency its seed lacks, offline first, and never fails on it"

## 2. The shim's loop VM (`coding-loop/FR-2130`)

- [ ] 2.1 Write `coding-loop/FR-2130/S1` in `packages/lagrange_host/test/loop_host_mix_test.exs` and move `deployment/FR-1676/S4`'s expected argv; then let `lagrange-mix` start the loop VM as `mix do deps.loadpaths --no-deps-check --no-compile + ARGS`. {tokens: 15000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:498 -- the VM started as `mix ARGS`, with Mix's deps check.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- `coding-loop/FR-2130/S1` (the real mix gets `lagrange.loop status`).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_mix_test.exs` green.

## 3. Gates and the probe

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix format`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate prepare-a-checkout-without-waiting-for-a-seat --strict` and the precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
- [ ] 3.2 {probe} {no-behavior: a measurement} After landing and a converge of 178's loop_host role, run `mix lagrange.loop prepared --days 2` in the RESHER loop on 178 and write the `Probe-result:` note here. Verify: wall median under 60 s, 90th percentile under 180 s, `without a mix command` equal to the count. {after: 3.1} {tokens: 3000} {tier: standard}
