## 1. The host seat

- [x] 1.1 Write `testing/FR-1231/S1` to `S3` first in `packages/gatehouse/test/gatehouse/host_heavy_seat_test.exs` with two OS processes on distinct product ports; S1 is red on the base, where both run at once. Then add the host seat of design D1 to `Gatehouse.HeavyRun.hold/2`, taken after the product port. Verify S1 to S3 and the existing `testing/FR-935` scenarios. Oracle: taking the host seat before the product port lets a waiting run hold a host seat and fails S1's order; a seat that survives its holder fails S3.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- `hold/3` took the host seat before its product seat, so a run waiting for its own product held the host seat
  Caught-by: packages/gatehouse/test/gatehouse/host_heavy_seat_test.exs:114 -- "a run waiting for its own product's seat holds no host seat"

## 2. The host

- [x] 2.1 {person: person/001-converge-the-host-bound-on-the-loop-host.md} After 1.1, write the bound into the `loop_host` role's tenant environment and `prepush` units, and wrap a product's script push gate in `mix gatehouse.heavy --` (design D3), with the role's Molecule scenario asserting the variable in the unit. Verify the scenario and `mix host.converge --check` on staging. {no-behavior: role configuration graded by its scenario}
  Evidence: on the staging loop host dev1, 2026-11-16, the role converge wrote the bound and a user unit prints `GATEHOUSE_HOST_HEAVY_RUNS=2` (`systemd-run --user --wait --pipe printenv`); converge failed=0. The Molecule scenario asserts the variable (`molecule/loop_host/verify.yml:369-370`). `mix host.converge --check` reported changed=3 from repo.yml and retire.yml tasks that are not idempotent, unrelated to this bound; change lane/converge-idempotent fixes them.
- [x] 2.2 {person: person/002-measure-two-products-prepush-together.md} Start the RESHER and Lagrange `prepush` together on the loop host twice and record the wall-clock and the timeout count under this task with `MEASURED <date>`. {no-behavior: a measurement} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate take-heavy-run-turns-across-a-hosts-products --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
