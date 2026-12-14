## 1. A refused key fails the route in seconds (`coding-loop/FR-2253`)

- [x] 1.1 Write `coding-loop/FR-2253/S1` to `S3` first in `packages/lagrange_host/test/loop_host_mix_test.exs`, with the file's stand-in ssh printing "Permission denied (publickey)." or "Host key verification failed." and exiting 255, and a scratch warm checkout for S3; S1 is red on the base, which polls for `LAGRANGE_MIX_MAX_WAIT_S`. Then in `lagrange-mix` classify an ssh 255 by its error line, drop a refusing host from the run's hosts, write the line and the `build:refused:HOST CLASS` row, send a light gate to the warm checkout as on exit 75 (`deployment/FR-2022`), and exit 69 before the first poll when no host is left and the run cannot start here. Verify the file passes on a host that is not converged, and `bash -n` and `shellcheck -S warning` on the shim. {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- classify every ssh 255 as busy again; the S1 prepush polls and exceeds its bound.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs "a prepush on a refusing check host ends in seconds" (coding-loop/FR-2253/S1)
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- keep a refusing host in the run's hosts; the S2 stand-in ssh is called for the primary twice.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs "a refusing primary is skipped for the next host" (coding-loop/FR-2253/S2)
- [x] 1.2 Write `coding-loop/FR-2253/S4` first in `packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs` over a fixture collector directory and `build-fallback.log`; red on the base, which raises only from three collector probes. Then make the check-host half of `Lagrange.Loop.HealthPass.Units` raise `checkhost:refused:HOST` from the first `build:refused:HOST` row newer than the last pass. Verify the file. {after: 1.1} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex -- ignore `build:refused:` rows; S4 raises nothing.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs "the first refusal row raises the alert" (coding-loop/FR-2253/S4)

## 2. The fleet authorizes every routing host (`deployment/FR-2307`)

- [x] 2.1 Write `deployment/FR-2307/S1` to `S3` first in `packages/lagrange_host/test/host_fleet_derive_test.exs`; S1 is red on the base, where `seats_of/2` is empty for a `:check` row. Then in `packages/lagrange_host/lib/lagrange_host/fleet.ex` derive the check hosts of any row with `checks:`, count it in `clients/2`, and refuse a routing row with no `fleet_key` or a `checks:` entry that is no check host. Verify the fleet tests pass. {tier: standard}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- keep the `role?(me, :loop)` guard in `seats_of/2`; `ci` does not authorize `ovf`.
  Caught-by: packages/lagrange_host/test/host_fleet_derive_test.exs "a check-only host that routes to the CI host is its client" (deployment/FR-2307/S1)
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- accept a routing row with no `fleet_key`; the fleet reads without a refusal.
  Caught-by: packages/lagrange_host/test/host_fleet_derive_test.exs "a routing row with no fleet key is refused" (deployment/FR-2307/S2)
- [ ] 2.2 {needs: person} {no-behavior: a converge} After 1.1 and 2.1 land, add `checks:` to the 130 row of the fleet, converge 178 and 130, and verify that 178's managed block holds 130's fleet key and that `mix prepush` through the shim on 130 reaches a seat of 178; then drop the `check-host-178` stopgap row of 2026-12-10 and converge again. {after: 2.1} {tier: mechanical}

## 3. A slow lane runs on touch (`testing/FR-2082`)

- [ ] 3.1 Write `testing/FR-2082/S1` to `S4` first in a new `packages/gatehouse/test/gatehouse/tests/lanes_deferred_test.exs`, with the git checkout fixture of `affected_since_base_test.exs` and a fixture lane table whose lanes run a stub command; S1 is red on the base, which starts every lane. Then read `deferred: [touch: [glob]]` in `Gatehouse.Tests.Lanes`, start a deferred lane only when the base diff touches a glob or its tests' closure (`testing/FR-1066`), print the deferred line, name the deferred lanes in the verdict note, run every lane with no base or `GATEHOUSE_DEFERRED=run`, and refuse a malformed entry at load. Verify the file. {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- ignore `deferred:`; S1 starts `browser`.
  Caught-by: packages/gatehouse/test/gatehouse/tests/lanes_deferred_test.exs "an untouched slow lane is not started" (testing/FR-2082/S1)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- defer in a run with no base; S3 starts `test` only.
  Caught-by: packages/gatehouse/test/gatehouse/tests/lanes_deferred_test.exs "a run without a base runs every lane" (testing/FR-2082/S3)
- [ ] 3.2 {no-behavior: docs} Document `deferred:` and `GATEHOUSE_DEFERRED` in `packages/gatehouse/usage-rules.md`, and name in the hand-back RESHER's `committed` lane of `tools/gates/test_lanes.ex` for RESHER's own change (its `browser` lane already runs only at night). Verify `mix openspec.check` passes. {after: 3.1} {tier: mechanical}

## 4. A heavy seat kept for a landing (`deployment/FR-2308`)

- [ ] 4.1 Write `deployment/FR-2308/S1` and `S2` first in a new `packages/gatehouse/test/gatehouse/heavy_queue_land_seats_test.exs`, over the ticket fixtures of `heavy_queue_test.exs`; S1 is red on the base, which admits the third lane run. Then in `Gatehouse.HeavyRun.Queue` read `GATEHOUSE_HEAVY_LAND_SEATS`, clamp it below the seat count, hold a lane run while admitting it would leave fewer kept seats, name the reason and the kept seats in `heavy status`, and render the variable in the `loop_host` role from `lagrange_loop_lane_gate_land_seats`. Verify the file and `packages/gatehouse/test/gatehouse/heavy_queue_test.exs`. {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- admit a lane run on any free seat; S1 admits the third lane run and the land run waits.
  Caught-by: packages/gatehouse/test/gatehouse/heavy_queue_land_seats_test.exs "a landing's prepush starts while lane prepushes fill the other seats" (deployment/FR-2308/S1)
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- drop the clamp; S2 admits no run.
  Caught-by: packages/gatehouse/test/gatehouse/heavy_queue_land_seats_test.exs "the kept seats never take every seat" (deployment/FR-2308/S2)

## 5. The metric

- [ ] 5.1 {no-behavior: a measurement} Before task 1.1 lands, read the `prepush` and `green-full` verdict rows of the last 7 days of the verdict stream on 178 and the `lagrange-prepush` logs on 130, and record per repository the p50 and p90 of `ended_at` less `started_at`, green runs and all runs apart, with `MEASURED <date>` in `docs/agents/measurements.md`. Oracle: one row per repository and figure, naming the stream and the run count. {tier: mechanical}
- [ ] 5.2 {no-behavior: a measurement} After each group of the proposal's lever table reaches 178 and 130 (rows 1-2, 3-4, 5-6, 7-10), repeat 5.1 over the 7 days after it and record the rows the same way, with the group named. Oracle: RESHER p90 at most 1200 s and Lagrange p90 at most a third of 5.1's healthy p90 after the last group; a group that moves neither figure is named in the row. {after: 5.1} {tier: mechanical}

## 6. Gates

- [ ] 6.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate cut-the-prepush-wall-to-a-third --strict`. Verify each exits 0. {tier: gate}
