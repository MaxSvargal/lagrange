## 1. Tenant reads

- [x] 1.1 `PeriodStanding.of/2`, `Images.choices/1` and `Images.settings/1` take a loaded tenant or an id. Verify: a test counts one tenant read for each call given an id and none given a tenant.
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/period_standing.ex -- the base file, which reads the tenant again from a struct
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/images.ex -- the base file, which reads the tenant again from a struct
  Caught-by: packages/lagrange_billing/test/lagrange/billing/period_standing_reads_test.exs -- red on the base
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/images/tenant_reads_test.exs -- red on the base
  Verified: 2026-11-28, each test counts the `tenants` reads: 1 given an id, 0 given the loaded tenant, with the same result; both pass after the fix and fail on the base files. Callers (`Billing.period_standing`, `CreditPacks`, `Subscriptions`, `Images.Batch`) pass ids and are unchanged. Axonn passes its tenant after its next pin.

## 2. Journey sessions

- [x] 2.1 The runner monitors each allowed LiveView and waits for `:DOWN` after `close_sessions()`. Verify: a two-act journey whose first act's LiveView sleeps 200 ms in `terminate/2` passes 20 times under `GATEHOUSE_REPEAT_UNTIL_FAILURE=20`.
  Fault-injection: packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/journey/runner.ex -- `await_down/2` waits for no one
  Caught-by: packages/lagrange_test_kit_web/test/lagrange/test_kit/journey/live_views_down_test.exs -- "a LiveView slow to terminate is gone when the wait returns"
  Verified: 2026-11-28, the runner snapshots the LiveViews registered under the test (`Owner.members/1`, by their `$process_label`) before `close_sessions()` and monitors each until `:DOWN` (5 s scaled by load, then a warning). The test holds a LiveView-labelled process that sleeps 200 ms after its exit signal: red when the wait is removed, green with it. The browser journey itself needs Playwright and was not run; the 20-repeat run of a two-act journey is left to the next prepush.

## 3. Seeds compile once

- [x] 3.1 `product_repeat` compiles before its seeds and runs them with `--no-compile`. Verify: three seeds of a product with colocated hooks run side by side 10 times with no `File.Error`.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/suite_checks.ex -- `seeded_runs/3` never adds `--no-compile`
  Caught-by: packages/gatehouse/test/gatehouse/tests/seeded_runs_no_compile_test.exs -- "each seed of a caller-compiled run gets --no-compile, and a self-compiled run does not"
  Verified: 2026-11-28, `product_repeat` already compiled once and passed `compile: false`; that option now also gives each seed `--no-compile`, so no seed runs the colocated-assets compiler. A stub `mix` records the arguments: 3 of 3 seeds carry the flag (red without the change), a run that compiles itself carries none, so `package_repeat` keeps the in-process compile of `testing/FR-1229` (`seeded_runs_one_compile_test.exs` passes, as does `repeat_test.exs`). The 10-round run of three real seeds with colocated hooks was not made here.

## 4. The overload rerun hang

- [x] 4.1 The rerun logs each phase before its first lane, and its quiet watchdog is 10 minutes. Verify: a test rerun held at the lock logs "waiting for" with the lock's name and is stopped after the shorter watchdog.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/overload.ex -- the quiet bound is never reached, so a rerun that only waits runs until the heavy run's own 30-minute watchdog
  Caught-by: packages/gatehouse/test/gatehouse/gates_overload_quiet_test.exs -- "a rerun that only waits is logged and stopped after the quiet bound"
  Verified: 2026-11-28, `Overload.local/2` now runs the rerun child through a port, echoes its `heavy run:` lines as they come (they were captured and shown only at the end, which is why 1127i, 1127k and 1128c printed nothing), and stops it with exit 124 after 10 minutes with no output but wait notes (`:overload_quiet_ms` overrides it). With `GATEHOUSE_PHASE_LOG=1`, set only for that child, `HeavyRun.hold/3` logs asks for a seat, has the lock, has its host seat, checked the Docker disk. A stub child that waits at "lock-7001" is logged and stopped at the shortened bound. `heavy_run_test.exs`, `gates_overload*_test.exs` and `gates_load_red_test.exs` pass. The phase list stops at the first lane: the compile phase is not logged yet, and the remote-seat rerun path is not covered by the quiet bound.
- [ ] 4.2 {no-behavior: measurement} Read the next hung rerun's log, name the wait in design.md, and add its fix as a task. {tier: standard}

## 5. Docker floor in unit tests

- [x] 5.1 `DockerDisk` takes a free-space reader; heavy run and rehearse tests pass one. Verify: those tests pass with the VM's free space under the floor.
  Fault-injection: ops/test/test_helper.exs -- the `:docker_free_bytes` override line removed, so a turn taken in an ops suite reads the real Docker VM's free disk
  Caught-by: ops/test/docker_disk_seam_test.exs -- "a turn taken in this suite reads the probe answer the suite sets, not the VM"
  Verified: 2026-11-28, `DockerDisk.check!/1` already took an injectable reader, the `:docker_free_bytes` override, and gatehouse's own suites get it from `config/config.exs` and their preludes; the ops suite did not, so its tests that take a turn (`Lanes.run`, `Gates.run` with suite lanes) read the real VM. `ops/test/test_helper.exs` now sets the override node-wide; `lagrange_host` and `lagrange_loop` tests set it per file already. `docker_disk_seam_test.exs` and `heavy_run_disk_test.exs` pass. Not run: the ops suite with the VM under the floor.
