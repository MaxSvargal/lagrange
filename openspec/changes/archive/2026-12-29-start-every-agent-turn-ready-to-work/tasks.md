## 1. Behaviour

- [x] 1.1 Count the runner's own `mix` children as work in `Lagrange.Loop.Watch` (`coding-loop/FR-10149`, design D1). {tokens: 20000} {tier: deep}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_keeps_work_running_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:2868 -- `@gates` without format, deps.get, deps.compile and compile
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_keeps_work_running_test.exs:226 -- "a silent live loop whose runner child mix #{task} still runs is left alone"
- [x] 1.2 Bring a slot's deps to the lock an answer's base merge brought (`coding-loop/FR-10150`, design D2). {tokens: 30000} {tier: deep}
  Verify: `cd packages/lagrange_loop && mix test test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:6545 -- `merged_deps/4` replaced by `:ok`
  Caught-by: packages/lagrange_loop/test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs:144 -- "an answer that merges a base with a new lock brings deps to it before the turn"
- [x] 1.3 Resolve relative links in the per-account build copy and pass `LAGRANGE_LOOP_HOST` to a turn as another account (`coding-loop/FR-10151`, design D3). {tokens: 25000} {tier: deep}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/build_per_account_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:60 -- the link rewrite loop removed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs:127 -- "a relative link of the build tree still resolves in the account's copy"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:480 -- `loop_host/1` left out of the turn's env
  Caught-by: packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs:145 -- "a turn as another account gets the loop's host profile and the agent actor"
- [x] 1.4 Name an empty turn's cause in its harness fault, alert key and ask (`coding-loop/FR-10152`, design D4). {tokens: 20000} {tier: deep}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/empty_turn_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health.ex:34 -- alert key without the cause
  Caught-by: packages/lagrange_loop/test/lagrange/loop/empty_turn_test.exs:144 -- "a turn that cannot start opens an alert keyed by host and cause"
- [x] 1.5 Give each pool user lingering, subordinate ids and a rootless engine in role `loop_host` (`deployment/FR-9344`, design D5). {tokens: 25000} {tier: deep}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_subids_test.exs test/loop_host_pool_engines_test.exs --include local_play` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/subids.yml:9 -- pool users left out of the plan's accounts
  Caught-by: packages/lagrange_host/test/loop_host_subids_test.exs:126 -- "each pool user gets a range of its own after the loop owner's"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/linger.yml:9 -- the loop over the owner only
  Caught-by: packages/lagrange_host/test/loop_host_pool_engines_test.exs:23 -- "the loop owner and each pool user linger"

## 2. Host

- [x] 2.1 Converge role `loop_host` on 178 and check each pool user has `/run/user/UID/docker.sock`. {tokens: 5000} {tier: deep} {no-behavior: moved to verify-finished-changes-on-their-hosts}
