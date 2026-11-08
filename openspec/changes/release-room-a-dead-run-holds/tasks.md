## 1. ex_sandbox

- [x] 1.1 In `ExSandbox.Mechanism.Beam.list_running/0`, compare `launched[:stopped] == true`; verify with a mechanism test that lists a started sandbox; oracle: on the current tag the test raises `BadBooleanError`. Released as ex_sandbox v1.12.1 (`aa991c7`); its test is `test/mechanism/beam/list_running_test.exs` and raised `BadBooleanError` with the old filter.
- [x] 1.2 Move Lagrange's `ex_sandbox` pin to the tag carrying 1.1: `v1.12.1` in `lagrange_browser`, `lagrange_hosting` and `lagrange_model_access`.

## 2. The sweep

- [x] 2.1 Add `Placement` `update :renew` and `Gateway` `update :recount`; verify by compiling and by 2.2's tests.
- [x] 2.2 Add `Placements.sweep/0` releasing placements whose record is settled or whose lease expired, then recounting each gateway; verify `sandbox/FR-307/S1`, `S2`, `S3` and `sandbox/FR-309/S1`; oracle: with the settled check removed S1 keeps the placement.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex -- `state in AshSandbox.RegistryTemplate.settled_states() &&` became `false &&`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/placement_sweep_test.exs -- "a failed record's placement is released and its memory returned"
  Result: the same edit also failed S4 and S6.
- [x] 2.3 Renew in `admit/2`'s holder every third of `:lease_ttl_ms`; verify `sandbox/FR-307/S3` with a 300 ms lease; oracle: without the renewal the placement is released.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex -- `await_release(ref, sandbox_id, renew_every_ms())` became `await_release(ref, sandbox_id, :infinity)`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/placement_sweep_test.exs -- "a live run's holder renews its lease, and a live record keeps its placement"

## 3. Where it runs

- [x] 3.1 Drop `placed?/1` from `release/3`; sweep in `register_local/0` with and without a placed mechanism; verify `sandbox/FR-307/S4` and `S5`; oracle: on main S4 keeps the placement.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex -- `release/3` regained `if placed?(mechanism)` and `register_local/0` lost `release_dead()`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/placement_sweep_test.exs -- "a placement made under a placed mechanism is released when none is placed any more"
- [x] 3.2 Sweep after reconciliation in `Reconcile.perform/1`, also when a mechanism raises; verify `sandbox/FR-307/S6` with a raising fake mechanism; oracle: without the `after` the placement stays.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/reconcile.ex -- the `after` calling `release_dead/0` and `recount/0` was deleted
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/placement_sweep_test.exs -- "reconciliation releases dead placements even when a mechanism raises"
  Result: the same edit also failed "reconciliation sets a drifted gateway's reservation to its placements' sum".
- [x] 3.3 Sweep once on the first refusal in `reserve_local/4` and log the holders when the wait ends; verify `sandbox/FR-308/S1` and `S2`; oracle: without the sweep S1 answers `:no_capacity`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex -- `release_dead()` was deleted from `reserve_after_sweep/3`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/placement_sweep_test.exs -- "a run refused only because of a dead run's room is placed without waiting"

## 4. Gates

- [x] 4.1 `mix precommit` and the `lagrange_hosting` suite green (522 passed, 2026-11-08).

## 5. On staging (operator)

- [ ] 5.1 After Axonn takes the pin and deploys, read `hosting_beam_placements` on the local gateway: no active row whose record is settled, and `memory_reserved_mb` equals the active rows' sum.
