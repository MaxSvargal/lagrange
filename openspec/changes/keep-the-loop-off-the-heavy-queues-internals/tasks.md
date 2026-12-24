## 1. The public functions

- [ ] 1.1 Create `packages/gatehouse/test/gatehouse/heavy_run_loop_interface_test.exs` with a `# protects:` header for `gates/FR-080`, and write `S1` and `S2` first over a temporary heavy state directory (the setup `heavy_queue_test.exs` uses), red while the functions do not exist. Then add `record_run/3`, `view/1`, `aged/1`, `proof_holder/0` and `ticket_kind/1` to `Gatehouse.HeavyRun` as design D1 states, declare `@moduledoc tier: :public` on it, and record the surface with `mix gatehouse.api --write gatehouse`. Verify `S1`, `S2`, `heavy_queue_test.exs`, `heavy_seat_test.exs` and `mix gatehouse.api`. Oracle: a `record_run/3` that writes outside `Tickets.locked/2` finishes while `S1`'s holder keeps the lock and fails `S1`. {tokens: 30000} {tier: standard}
  Fault-injection: `view/1` reading the seat name of `File.cwd!()` instead of `root`.
  Caught-by: `gates/FR-080/S2` with a root other than the cwd.

## 2. The loop

- [ ] 2.1 Create `packages/lagrange_loop/test/lagrange/loop/heavy_run_interface_test.exs` with a `# protects:` header for `gates/FR-080`, and write `S3` first, green on the base for its report half (a characterization of today's queue lines) and red on its `git grep` half. Then make `Lagrange.Loop.Gate`'s recorded run call `Gatehouse.HeavyRun.record_run/3`, `StateReporter` default its `:seat`, `:tickets` and `:host` options lazily from `Gatehouse.HeavyRun.view/1` and call `ticket_kind/1`, and `HostProfile` call `aged/1` and `proof_holder/0`. Verify `S3`, `state_reporter_test.exs`, `load_admission_aged_test.exs`, `gate_spend_test.exs`, `gate_log_test.exs` and `gate_route_test.exs` green. Oracle: a `StateReporter` that reads `view/1` eagerly calls the real queue in a test that passes `:tickets`, which the file's stubbed-tickets case catches by its expected empty history. {tokens: 40000}
  Fault-injection: `HostProfile.aged/1` passing `nil` through without the `Records.state_dir/0` default.
  Caught-by: `load_admission_aged_test.exs`, the case with no state dir given.

## 3. The boundary

- [ ] 3.1 After 2.1, remove the loop's package-surface rows (or `surface.baseline` rows) for `Gatehouse.HeavyRun.Queue`, `Queue.Tickets` and `Records`, and give `Seat`, `Remote` and `Route` one row each for `packages/lagrange_loop/lib/lagrange/loop/gate/route.ex` with design D2's reason. Verify `mix gatehouse.step package_surface` green and that adding `Gatehouse.HeavyRun.Queue.dir()` to `state_reporter.ex` makes it red. {tokens: 15000}
  Fault-injection: a surface row for `Queue` left in place.
  Caught-by: the step's stale-row finding (`platform/FR-040`).

## 4. Gates

- [ ] 4.1 Run `mix precommit`, the `gatehouse` and `lagrange_loop` suites, `mix gatehouse.openspec.check` and `openspec validate keep-the-loop-off-the-heavy-queues-internals --strict`; verify each exits 0. {no-behavior: gate runs} {tokens: 10000} {tier: standard}
