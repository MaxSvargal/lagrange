## 1. One current build for all lanes (`testing/FR-9177`)

- [x] 1.1 Write `testing/FR-9177/S1` and `S2` in `packages/gatehouse_openspec/test/gatehouse/open_spec/warm_current_source_test.exs`, then make `Gatehouse.OpenSpec.Warm.warm/2` bring a stale sibling's test build current with `mix deps.loadpaths` under the hang bound before it copies. {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_ENV=test mix test test/gatehouse/open_spec/warm_current_source_test.exs test/gatehouse/open_spec/warm_worktree_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex:126 -- a `warm/2` that copies without `current/2` leaves the lane's manifest missing and prints no holder.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/warm_current_source_test.exs:47 -- "a stale sibling build is brought current there once, and the lane copies it current", and the S2 test at line 66.

## 2. No account's build root in a lane (`testing/FR-9178`)

- [x] 2.1 Write `testing/FR-9178/S1` in the same file, then make `Gatehouse.OpenSpec.LaneNew.clone_in/2` leave out `_build/as-*`. {tokens: 10000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_ENV=test mix test test/gatehouse/open_spec/warm_current_source_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:340 -- a `copy_build/2` that keeps every entry copies `as-dev2bel`.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/warm_current_source_test.exs:91 -- "a clone of the build leaves out each account's own build root".

## 3. A coder's root of foreign files is copied again (`deployment/FR-9345`)

- [x] 3.1 Write `deployment/FR-9345/S1` in `packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs`, then make the `as_user` script of `Lagrange.Loop.Agent.Cli` copy a root holding another account's path again and name a path still foreign on stderr. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test mix test test/lagrange/loop/build_per_account_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:57 -- a skip test without the ownership check keeps the cloned root.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs:128 -- "a root of this account's name holding another account's files is made again".
