## 1. The preparation (`coding-loop/FR-2128`, `coding-loop/FR-2129`)

- [x] 1.1 Write `coding-loop/FR-2129/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/prepare_on_seat_host_test.exs`; then let `Lagrange.Loop.Worktree.prepare/2` record `steps_ms` and `remote`, and `Lagrange.Loop.Prepared` report and print each step's median and the count without a mix command. {tokens: 20000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/worktree.ex:334 -- each step's wall recorded as 0.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prepare_on_seat_host_test.exs -- `coding-loop/FR-2129/S1` (`steps_ms` all 0).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/prepare_on_seat_host_test.exs` green.
- [x] 1.2 Write `coding-loop/FR-2128/S1` and `S2` in the same file; then add `Lagrange.Loop.Worktree.seat_built?/1`, skip the steps and the ready check when it holds, and let `Lagrange.Loop.Gate` call it instead of its own copy. {tokens: 20000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/worktree.ex:316 -- `seat_built?/1` never matches `lagrange-mix`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prepare_on_seat_host_test.exs -- `coding-loop/FR-2128/S1` (the runner called four times).
  Verify: the same file, then `gate_route_compile_test.exs`, `prepared_event_test.exs`, `worktree_prepare_steps_test.exs`, `worktree_ready_test.exs`, `worktree_test.exs`, `slot_test.exs`, `slot_share_test.exs`, `offline_fetch_test.exs`, `prepare_broken_git_dep_test.exs`, `product_build_test.exs` and `platform_crash_test.exs` green.
- [x] 1.3 Write `coding-loop/FR-2128/S3` as an example table and move `S1`; then let `Lagrange.Loop.Worktree.prepare/2` on a shim host run `deps.get` alone with the toolchain's mix, offline first (`coding-loop/FR-448`), logging a failure without failing the preparation. Red on the base, where a git dependency the seed lacks is never fetched into a slot.
  Verify: on 178 through `files:` on `prepare_on_seat_host_test.exs` and `offline_fetch_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/worktree.ex -- a shim host runs no `deps.get`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prepare_on_seat_host_test.exs -- "a shim host fetches a dependency its seed lacks, offline first, and never fails on it"

- [x] 1.4 Test `coding-loop/FR-2128` for a lane and a session: on a shim host the session hook sets `core.hooksPath` with git where only `gatehouse.githooks` is left to run, and `mix gatehouse.lane.new` runs no ready check on dependencies copied from its lock's cache. `Gatehouse.Executable.seat_built?/1` is the one test of a shim host, which `Lagrange.Loop.Worktree.seat_built?/1` calls. Measured 2026-12-29 on the loop host at load 55 to 75: a lone `mix gatehouse.githooks` 117.5 s and the ready check 71.8 s, both waiting for a seat that leaves nothing in the lane.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- the hook never calls `seat_hooks`
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs -- "coding-loop/FR-2128 a prepared checkout whose mix is lagrange-mix sets its hooks without a run"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex -- `seat_ready?/2` is always false
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_ready_test.exs -- "coding-loop/FR-2128 a lane whose mix is lagrange-mix runs no check on dependencies of its lock's cache"
- [x] 1.5 Test `testing/FR-9176` for the copy's listing: `Gatehouse.OpenSpec.LaneNew.clone_in/2` names the config files with a plain `git ls-files -- config`. It listed the whole checkout with `--modified`, which reads all 20,000 tracked files once the index's stats are stale: 50 s of a lane's 60 s copy, measured 2026-12-29.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex -- the listing takes `--modified` over the whole checkout
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_reuse_build_test.exs -- "testing/FR-9176 the copy reads no tracked file to list the config files"

## 2. The shim's loop VM (`coding-loop/FR-2130`)

- [x] 2.1 Write `coding-loop/FR-2130/S1` in `packages/lagrange_host/test/loop_host_mix_test.exs` and move `deployment/FR-1676/S4`'s expected argv; then let `lagrange-mix` start the loop VM as `mix do deps.loadpaths --no-deps-check --no-compile + ARGS`. {tokens: 15000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:498 -- the VM started as `mix ARGS`, with Mix's deps check.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- `coding-loop/FR-2130/S1` (the real mix gets `lagrange.loop status`).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_mix_test.exs` green.

## 3. Gates and the probe

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix format`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate prepare-a-checkout-without-waiting-for-a-seat --strict` and the precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
- [x] 3.2 {probe} {no-behavior: a measurement} After landing and a converge of 178's loop_host role, run `mix lagrange.loop prepared --days 2` in the RESHER loop on 178 and write the `Probe-result:` note here. Verify: wall median under 60 s, 90th percentile under 180 s, `without a mix command` equal to the count. {after: 3.1} {tokens: 3000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
