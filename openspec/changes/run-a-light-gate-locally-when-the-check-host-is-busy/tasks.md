## 1. A busy light gate runs in the warm checkout here (`deployment/FR-2022`)

- [ ] 1.1 Write `deployment/FR-2022/S1` to `S4` in `packages/lagrange_host/test/loop_host_mix_local_test.exs` over the shim, the entry and a scratch warm clone, then change `lagrange-mix`: on exit 75 a light command runs `lagrange-mix-seat` in `LAGRANGE_MIX_WARM/REPO` under the checkout's `flock`, at nice 19, after checking its `mix.lock` files against the sent tree's, and puts the checkout back at its HEAD; each appended verdict row gets `host`. `lagrange-mix-seat` runs `LAGRANGE_MIX_SEAT_MIX`; `nobuild.yml` installs it beside the shim; `lagrange-health-units` leaves `local:` beams out. The assertion of `testing/FR-1609/S3` in `test/loop_host_mix_test.exs` adds the row's `"host":"gate@seat"`. {tokens: 60000} {tier: standard}
  Fault-injection: run every busy command in the warm checkout, the light check dropped (run on this lane: S2 red); skip the lock and run beside the holder (S3); drop the `mix.lock` comparison (S4); append the rows without `host` (S1).
  Caught-by: `deployment/FR-2022/S1`, `deployment/FR-2022/S2`, `deployment/FR-2022/S3`, `deployment/FR-2022/S4`.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_mix_local_test.exs test/loop_host_mix_test.exs` green.

## 2. Gates and the host

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate run-a-light-gate-locally-when-the-check-host-is-busy --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
- [ ] 2.2 {needs: host dev2} {no-behavior: a measurement} After the converge on 130, point `LAGRANGE_MIX_WARM` at the RESHER bridge's warm clone, retire the bridge, and record in this task the light gates that ran with `"host":"local"` while 178 answered 75. {after: 1.1} {tokens: 5000} {tier: standard}

## 3. Runs that cannot change the result (lane lgwaste-1220)

- [ ] 3.1 Write `deployment/FR-9363/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_join_test.exs` over the entry with a stub seat run, red on the base, whose key for a `mix:` gate carries the entry's pid. Then key a `mix:` gate by tree and SPEC in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`, and have a joiner copy the run's result archive to its stdout once the run ends. Verify S1, S2, `deployment/FR-447` and `deployment/FR-1677/S1`. Fault-injection plan: keep `$$` in the `mix:` key; S1 sees three seats. {tokens: 60000} {tier: standard}
- [ ] 3.2 Write `deployment/FR-9364/S1` and `S2` first in `packages/lagrange_host/test/loop_host_mix_local_test.exs`, `packages/gatehouse/test/gatehouse/project_steps_test.exs` and `ops/test/gates/read_only_beside_test.exs`, then run a source-tree command in place in `lagrange-mix`, give `source_rules` its compile need only when its rule modules need one, and give `readonly` and `task_ledger` none in `ops/lib/gates.ex`. {after: 1.1} {tokens: 40000} {tier: standard}
  Fault-injection: drop the `in_place` call (S1 red); drop `MIX_OS_CONCURRENCY_LOCK=0` (S1 waits on the lock until its timeout); accept every step whatever it needs (S2 red); `built?` ignoring the project's modules (S2 red in gatehouse); empty `@diff_guards` (S1 red in ops).
  Caught-by: `deployment/FR-9364/S1`, `deployment/FR-9364/S2`.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_mix_local_test.exs` green.
- [x] 3.3 Write `deployment/FR-9364/S3` first in `packages/lagrange_host/test/loop_host_mix_local_test.exs`, red on the base, where `gatehouse.seat.install` waits for a seat; then add it to the commands `lagrange-mix` runs in place. {tokens: 10000} {tier: standard} {subject: Register a seat repository without a seat or a compile}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- the `gatehouse.seat.install` line of `in_place` dropped
  Caught-by: packages/lagrange_host/test/loop_host_mix_local_test.exs -- "the seat registration runs on this host's build, never on a seat"
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_mix_local_test.exs` green (15 tests).
