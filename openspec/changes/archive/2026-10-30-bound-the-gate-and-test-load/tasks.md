## 1. Gatehouse scheduling (lane A)

- [x] 1.1 `Gatehouse.Budget`: inputs, the formula, env pins, the one-line reason; the lane pool admits on live free memory. Verify: `testing/FR-901/S1`-`S3` with injected inputs.
  Fault-injection: packages/gatehouse/lib/gatehouse/budget.ex -- replaced the mem-bound's `div(max(inputs.available - reserve, 0), cost)` with `1_000_000` in plan/2
  Caught-by: packages/gatehouse/test/gatehouse/budget_test.exs:16 -- "memory bounds the lanes before CPU does, and the cases spread over them"
  - Fault-injection: packages/gatehouse/lib/gatehouse/budget.ex -- `if opts[:units]` turned to `if false` in plan/2; caught by budget_test.exs:58 "pins override the machine".
  - Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- the pool's admission test turned to `true`; caught by lanes_test.exs:79 "the pool admits a second unit only once memory has room for it".
- [x] 1.2 Every `mix test` lane passes `--max-cases` (F1). Verify: `testing/FR-902/S1`.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- with_max_cases/2 returns `args` unchanged
  Caught-by: packages/gatehouse/test/gatehouse/tests/lanes_test.exs:72 -- "a single lane runs under the budget's --max-cases too"
- [x] 1.3 `package_repeat` and `product_repeat` hold a unit per seeded VM; a product directory compiles once (F2, F10). Verify: `testing/FR-903/S1`, with a stub `mix` counting concurrent runs.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/repeat.ex -- packages/4 passes `slot: fn _kind, fun -> fun.() end` instead of `&Lanes.with_slot(table, &2, &1)`
  Caught-by: packages/gatehouse/test/gatehouse/tests/repeat_pool_test.exs:49 -- "package repeats run their compiles and seeds under the lanes' slots"
  - Measured 2026-10-30 (lane A, the stub `mix`, 6 changed packages x 3 seeds, pool pinned to 2): 18 VMs at once before, at most 2 after.
- [x] 1.4 A busy CPU bounds the lanes by its idle share, read from `top` or `/proc/stat`, not by the load average. Verify: `testing/FR-901/S4`.
  Fault-injection: packages/gatehouse/lib/gatehouse/budget.ex -- idle_cpus/1 returns every scheduler, ignoring the idle share
  Caught-by: packages/gatehouse/test/gatehouse/budget_test.exs:31 -- "a busy CPU bounds the lanes by its idle share, not by its schedulers"
  - Decided 2026-10-30: Spotlight inflates the load average while leaving the CPU mostly idle, so the CPU bound reads idle CPU over two samples.
- [x] 1.5 Child VMs get busy-wait off through `ERL_AFLAGS` and `MIX_OS_DEPS_COMPILE_PARTITION_COUNT` from the budget; an operator's value is kept; releases are untouched. Verify: `testing/FR-908/S1`.
  Fault-injection: packages/gatehouse/lib/gatehouse/budget.ex -- child_env/2 sets `MIX_OS_DEPS_COMPILE_PARTITION_COUNT` over an operator's value
  Caught-by: packages/gatehouse/test/gatehouse/budget_env_test.exs:9 -- "child VMs get busy-wait off and the budget's compile partitions, an operator's value kept"
  - Measured 2026-10-30 (gatehouse lanes_test, which spawns child mix VMs, two runs each): CPU 1.79/1.77 s before, 1.29/1.20 s after (-30%); wall 13.1/12.2 s before, 12.5/11.5 s after.

## 2. Lagrange ops gates (lane B)

- [x] 2.1 `boundary.packages` and sobelow take units from the pool; no hardcoded concurrency (F3, F11); the lane table pins only by env. Verify: the budget line in a precommit run. {no-behavior: concurrency now comes from the budget, whose logic 1.1 injects into}
  - Measured 2026-10-30 (`Ops.Gates.Runs.boundary_packages([])`, every package `_build` removed except gatehouse, kernel, test_kit and model_access): 614 s wall and 4764 MB peak tree RSS (1256 MB in one VM) before; 290 s and 982 MB (771 MB) after, printing `budget: lanes 1 (cpu-bound: 3 of 14 schedulers idle, ...)` on a busy machine.
- [x] 2.2 Package lanes seed a missing dependency build from a sibling (F4). Verify: a fresh package `_build` compiles its own code only; oracle: wall time before and after.
  Fault-injection: ops/lib/lanes.ex -- seed_builds/2 takes sources from `main_libs(root)` only, dropping the siblings
  Caught-by: ops/test/seed_builds_test.exs:15 -- "a package compiles a shared Hex dependency once, never one it configures or a path one"
- [x] 2.3 A linked worktree seeds a missing dependency build from the main checkout by APFS clone, never a symlinked `_build`. Verify: `testing/FR-909/S1`.
  Fault-injection: ops/lib/lanes.ex -- seed_builds/2 drops `main_libs(root)` from its sources
  Caught-by: ops/test/seed_builds_test.exs:35 -- "a linked worktree seeds a missing dependency build from the main checkout"
  - Measured 2026-10-30 (lagrange_site, 18 deps, test env): a cold compile takes 9.7 s wall and 15.8 CPU-s; seeded, 6.4 s and 10.2 CPU-s.
- [x] 2.4 The compile-connected baseline matches the tree; the cheap chains are broken. Verify: `mix gatehouse.compile_connected` reports nothing. {no-behavior: two module attributes moved into function bodies and the baseline rewritten}
  - Measured 2026-10-30: 316 measured edges before, 311 after, with LagrangeTestKit to IdleDb/PoolWaits and Gatehouse.Registries to its four adapters broken; the baseline held 267 stale rows on old paths. The rest are inherent: Ash domain and extension DSL edges, Phoenix `use` macro edges.
  - Verified 2026-10-30: the test database already runs with `full_page_writes=off` (`database.ex`).

## 3. Test kit database (lane D)

- [x] 3.1 An own server's tmpfs and shm; machine-global partitions at most two (F6). Verify: `testing/FR-906/S1`.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex -- sizes/2 gives an own server the shared server's `{2, 8 * @gb, "256m"}`
  Caught-by: packages/lagrange_test_kit/test/examples/database_sizes_test.exs:9 -- "a machine-global run's own server takes a sixth of the VM, at most 1.5 GB"

## 4. Source scans (lane E)

- [x] 4.1 Recursive globs list through git (F8). Verify: `verification/FR-901/S1`.
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules.ex -- a `**` glob goes to `Path.wildcard` instead of the git listing
  Caught-by: packages/gatehouse/test/gatehouse/source_rules_test.exs:47 -- "a looping link back to the root does not stall either scan"
  - Measured 2026-10-30 (`source_rules`, warm cache): 10 s wall and 304 MB peak RSS before, 8 s and 413-457 MB after; cold 8 s and 314-368 MB before, 8-9 s and 392-496 MB after. The walk no longer follows a looping link, which before listed `packages/x/tmp/loop/packages/x/lib/a.ex`.
- [x] 4.2 Orphan scan files removed on save (F9). Verify: `verification/FR-902/S1`.
  Fault-injection: packages/gatehouse/lib/gatehouse/source_cache.ex -- removed the `drop_superseded(path)` call in save
  Caught-by: packages/gatehouse/test/gatehouse/source_cache_test.exs:29 -- "saving a scan removes its files under an older module hash and old-format files"

## 5. Tmp hygiene (lane F)

- [x] 5.1 WiringTest, MaintainTest and the old-names test build under the system temp dir and remove it (F7). Verify: their suites leave no `tmp/` link. {no-behavior: test setup moved to System.tmp_dir!/0; the link rule of 7.1 and the run hygiene check of 7.2 guard it}

## 6. Hosting and model access (lane H)

- [x] 6.1 Seen hostnames untouched past a certificate's life are swept (F14). Verify: `routing/FR-059/S1`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/routing/pacing.ex -- sweep/0 drops `delete_untouched_seen()`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/routing/pacing_sweep_test.exs:20 -- "a seen hostname untouched for 101 days is swept and one touched now is kept"
- [x] 6.2 Grants expire (F15). Verify: `model-access/FR-054/S1`.
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/cli/grants.ex -- sweep/1 deletes the counters without revoking the grant
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/cli/grants_sweep_test.exs:13 -- "the sweep revokes a grant older than a day with its counters and keeps a younger one"

## 7. Guards

- [x] 7.1 Walk rule and the test link rule. Verify: `verification/FR-903/S1`, `testing/FR-907/S1`; Lagrange's tree passes both.
  Fault-injection: ops/lib/gates/source_rules/core.ex -- rules/0 drops `walks()`
  Caught-by: ops/test/gates/no_root_walk_test.exs:16 -- "a root-wide wildcard in rule code is named, in either spelling"
  - Fault-injection: packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex -- the `:link` rule matches `{File, :ln_nope}` only; caught by test_hygiene_link_test.exs:5 "a link in a test is a hit naming its line and the replacement".
- [x] 7.2 Run hygiene check in the lane runner. Verify: `testing/FR-905/S1`, `S2`.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/watch.ex -- loops/2 matches no link
  Caught-by: packages/gatehouse/test/gatehouse/tests/lanes_test.exs:175 -- "a link back into the checkout fails the run, and an older one is removed"
  - Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- the lanes' exit statuses ignored; caught by lanes_test.exs:166 "a lane that writes into the checkout fails naming the path".
- [x] 7.3 Heap cap on rules and steps. Verify: `verification/FR-904/S1`.
  Fault-injection: packages/gatehouse/lib/gatehouse/capped.ex -- run/3 spawns with `kill: false`
  Caught-by: packages/gatehouse/test/gatehouse/source_rules_test.exs:143 -- "a rule over its heap cap is a finding naming it and the cap, and the others stand"
- [x] 7.4 Step peak memory in the summary, the baseline and `mix gatehouse.memory --write`. Verify: `verification/FR-905/S1`, `S2`.
  Fault-injection: packages/gatehouse/lib/gatehouse/memory.ex -- over/2 compares against ten times the baseline
  Caught-by: packages/gatehouse/test/gatehouse/memory_test.exs:16 -- "a step past double its baseline plus 100 MB fails naming its peak and baseline"
- [x] 7.5 Lane watchdog. Verify: `testing/FR-904/S1`.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/watch.ex -- cap multiplied by 1000
  Caught-by: packages/gatehouse/test/gatehouse/tests/lanes_test.exs:189 -- "a lane over its RSS cap is killed and named with its peak and the cap"

## 8. Measure and close

- [x] 8.1 Before and after numbers for lanes A, B and E, and one precommit against the old defaults: wall time and peak RSS. Verify: recorded here. {no-behavior: measurements}
  - Measured 2026-10-30, `mix precommit` on the whole diff: 57.0 s wall, 701 MB peak tree RSS (runs 48-65 s, 663-745 MB); before, on main with a smaller diff, 46 s and 587 MB. Step peaks in the summary: source_rules 140 MB, package_surface 241 MB, compile 43 MB.
  - Lanes A, B and E: in 1.3, 2.1 and 4.1.
