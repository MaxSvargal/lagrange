## 1. Heavy seats (`testing/FR-1448`, `testing/FR-1449`)

- [x] 1.1 Write `testing/FR-1448/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_away_test.exs`, and `testing/FR-1449/S1` and `S2` in `packages/gatehouse/test/gatehouse/heavy_one_order_test.exs`; red on the base. Then add `HeavyRun.away/2` around the overload rerun's remote run (design D1) and the arrival order to `HeavyRun.admit/2` and the queue's `take/3` (design D2); both change how `hold/3` keeps its seats, so they are one task. Verify both files, `gates_overload_test.exs` and the heavy queue tests. Oracle: holding the seat through the remote part fails `testing/FR-1448/S1`; admitting by retry rate fails `testing/FR-1449/S1`. {tokens: 80000}
Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps MIX_ENV=test mix test test/gatehouse/heavy_away_test.exs test/gatehouse/heavy_one_order_test.exs test/gatehouse/gates_overload_test.exs` -- 7 passed (one run in four failed one test under load 25; three reruns green).
Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- `away/2` runs `fun` without giving up the held seats.
Caught-by: packages/gatehouse/test/gatehouse/heavy_away_test.exs:101 -- "the seat is free while the step runs on another seat and held again after" and :118 failed.
Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/arrival.ex -- `first?/1` ignores the queue head's enqueue time.
Caught-by: packages/gatehouse/test/gatehouse/heavy_one_order_test.exs:80 -- "a queued run waiting first takes the freed seat before a later gate run" failed.
Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- `admit/2` ignores `since:`.
Caught-by: packages/gatehouse/test/gatehouse/heavy_one_order_test.exs:105 -- "a gate run waiting first takes the freed seat before a later queued run" failed.

## 2. Check host (`testing/FR-1450`)

- [x] 2.1 Write `testing/FR-1450/S1` first in `packages/gatehouse/test/gatehouse/gate_slot_bundle_test.exs` and `S2` in `packages/gatehouse/test/gatehouse/overload_refused_test.exs`; red on the base. Then bundle over the parents and rerun a refused step on another seat (design D3). Verify both files and `precommit_offload_test.exs`. Oracle: a bundle of `base..ref` alone fails S1. {tokens: 30000}
Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps MIX_ENV=test mix test test/gatehouse/gate_slot_bundle_test.exs test/gatehouse/overload_refused_test.exs test/gatehouse/precommit_offload_test.exs test/gatehouse/gates_overload_test.exs` -- all passed, carried from lane/idle-1121 onto the light rerun of `testing/FR-1476`.
Fault-injection: packages/gatehouse/priv/mix/gate_slot.exs -- `Offload.bundle/2` bundles over the mirror's base alone (main sends the commit over its parents since `c8037109b`).
Caught-by: packages/gatehouse/test/gatehouse/gate_slot_bundle_test.exs:84 -- "a commit the mirror already holds is sent" failed with "Refusing to create empty bundle".
Fault-injection: packages/gatehouse/lib/gatehouse/gates/overload.ex -- a seat's `{:refused, reason}` becomes `{1, out}`, as the base did.
Caught-by: packages/gatehouse/test/gatehouse/overload_refused_test.exs:97 -- "a seat that refuses the rerun passes it to a seat under its ceiling" and :110 failed.

## 3. Contracts (`coding-loop/FR-666`)

- [x] 3.1 Write `coding-loop/FR-666/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/watch_read_parse_once_test.exs`; red on the base. Then add `Contract.yaml/1` with its caches and read each text once in `DependencyMet` (design D4). Verify the file, the watch tests and the `gatehouse_openspec` contract and roadmap tests. Oracle: turning the cache off fails S1. {tokens: 45000}
Verify: `cd packages/lagrange_loop && MIX_ENV=test mix test test/lagrange/loop/watch_read_parse_once_test.exs` -- 3 passed; the watch, tasks, priority, locks and plan tests (100) and the `gatehouse_openspec` contract, dependency and roadmap tests (47) passed. Measured: design D4.
Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/contract.ex -- `yaml/1` parses on every call (both caches off).
Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_read_parse_once_test.exs:92 -- "four contracts and three edges onto one change parse four times" failed with 9 parses, and :98 and :108.

## 4. Placement and build roots (`coding-loop/FR-667`, `deployment/FR-494`)

- [x] 4.1 Write `coding-loop/FR-667/S1` first in `packages/lagrange_loop/test/lagrange/loop/runner_not_placed_test.exs`; red on the base. Then end a loop that is not placed as a recorded failure (design D5). Verify the file and the runner tests. Oracle: writing the failure into `worktree` fails S1. {tokens: 25000}
Verify: `cd packages/lagrange_loop && MIX_ENV=test mix test test/lagrange/loop/runner_not_placed_test.exs` -- 2 passed, with the runner tests.
Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `place/6` passes the failed `Worktree.create` result on as the worktree, as the base did.
Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_not_placed_test.exs:25 -- "a start from a branch that is gone ends failed with git's reason" and :35 failed with "Invalid value provided for worktree".
- [x] 4.2 Write `deployment/FR-494/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs`; red on the base. Then set the coder's build root and remove foreign build trees on a slot switch (design D6). Verify the file, `accounts_test.exs` and `slot_test.exs`. Oracle: the base shell line fails S1. {tokens: 25000}
Verify: `cd packages/lagrange_loop && MIX_ENV=test mix test test/lagrange/loop/build_per_account_test.exs test/lagrange/loop/accounts_test.exs test/lagrange/loop/slot_test.exs` -- 21 passed.
Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex -- the turn's shell line sets no `MIX_BUILD_ROOT`, as the base did.
Caught-by: packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs:63 -- "a turn as another account builds under _build/as-USER of the worktree, seeded once" failed with `left: ""`, and :84 failed with `Slot.own_build/2` undefined.
- [x] 4.3 Write a test first in `packages/lagrange_loop/test/lagrange/loop/metrics_steward_test.exs` where verdict, started and ask rows hold an empty time; red on the base with `{:error, :invalid_format}`. Then read a missing or malformed time as none in `Lagrange.Loop.Steward.Metrics`. Verify the file. Oracle: matching `{:ok, t, _}` on every time fails the test. {tokens: 10000}
Verify: `cd packages/lagrange_loop && MIX_ENV=test mix test test/lagrange/loop/metrics_steward_test.exs` -- 4 passed.
Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/metrics.ex -- every time matched as `{:ok, t, _} = DateTime.from_iso8601(iso)`, as the base did.
Caught-by: packages/lagrange_loop/test/lagrange/loop/metrics_steward_test.exs:169 -- "an empty time is no time" failed with a MatchError on `{:error, :invalid_format}`.

## 5. Failed changes (`coding-loop/FR-665`)

- [x] 5.1 Write `coding-loop/FR-665/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_failed_retry_test.exs`; red on the base. Then add `Lagrange.Loop.Failures` and its use in the watch, and the health settings `failed_retries:` and `failed_retry_hours:` (design D7). A failed change's wait line now names when it retries, so the existing assertions on the old line (`loop_health_test.exs` for `coding-loop/FR-271/S3` and the health keys, `platform_crash_test.exs` for `coding-loop/FR-324/S2`) read the new one, end time and loop id kept. Verify the file, `watch_stall_retry_test.exs`, `loop_health_test.exs`, `hand_back_test.exs` and `platform_crash_test.exs`. Oracle: retrying without the count fails S3. {tokens: 50000}
Verify: `cd packages/lagrange_loop && MIX_ENV=test mix test test/lagrange/loop/watch_failed_retry_test.exs test/lagrange/loop/watch_stall_retry_test.exs test/lagrange/loop/loop_health_test.exs test/lagrange/loop/hand_back_test.exs test/lagrange/loop/platform_crash_test.exs` -- all passed; the whole `lagrange_loop` suite passed but for two tests fixed here (`async_modules_test.exs`, `hand_back_test.exs:202`) and rerun green.
Fault-injection: packages/lagrange_loop/lib/lagrange/loop/failures.ex -- `decide/3` never ends a head `:final`, so the watch retries without the count.
Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_failed_retry_test.exs:79 -- "retries used up ask a person once and start nothing" failed, and :99 "no retries keeps a failed change for a person".

## 6. Gates

- [x] 6.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate free-the-loop-from-idle-waits --strict`. Verify each exits 0. {tokens: 10000}
  Verify: `mix gatehouse.openspec.ids` exit 0 (id collisions: 0); `mix gatehouse.openspec.check` exit 0 (openspec: clean, advisories outside this change); `openspec validate free-the-loop-from-idle-waits --strict` exit 0; `mix precommit` runs on the commit's tree through `task_commit`.
Verify: on the tree after `0459737` -- `MIX_ENV=test mix gatehouse.openspec.ids` exit 0, "id collisions: 0"; `MIX_ENV=test mix gatehouse.openspec.check` exit 0, "openspec: clean", with advisories only outside this lane (unreserved ids `monitoring-console/FR-014` to `FR-020` and `observability/FR-033` to `FR-038` of `watch-the-products-running-on-the-platform`, and the Decision lines of `connect-an-organization-to-outside-providers/scr/001`); `openspec validate free-the-loop-from-idle-waits --strict` exit 0; `mix precommit` green on the commit's tree through `task_commit`.

## 7. Commit gate (`testing/FR-1344`)

- [x] 7.1 Write a `testing/FR-1344/S4` test first in `packages/gatehouse/test/gatehouse/githooks_commit_gate_test.exs`: a partly staged commit's shadow worktree reads the checkout's `deps/`; red on the base. Then link the checkout's `deps/` into the shadow in `Gatehouse.CommitGate`. Found here: a partly staged task commit of this change was red on `boundary.packages` and `gettext`, "the dependency is not available", since both set `MIX_DEPS_PATH` to the shadow's own `deps/`. Verify the file and `reap_temp_worktrees_test.exs`. Oracle: a shadow without the link fails the test. {tokens: 15000}
Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps MIX_ENV=test mix test test/gatehouse/githooks_commit_gate_shadow_test.exs test/gatehouse/reap_temp_worktrees_test.exs` -- 8 passed; `githooks_commit_gate_test.exs` was split on main, the test is in the shadow file; red on the base.
Fault-injection: packages/gatehouse/lib/gatehouse/commit_gate.ex -- `checkout/3` links no `deps/` into the shadow, as the base did.
Caught-by: packages/gatehouse/test/gatehouse/githooks_commit_gate_shadow_test.exs:37 -- "the shadow worktree holds the deps of the checkout" failed: could not read `deps/dep/marker` in the shadow.
