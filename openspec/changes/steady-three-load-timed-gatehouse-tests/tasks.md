## 1. The three tests

Method for each: reproduce under `mix gatehouse.flake PATH --repeat 20 --load 2`
on `main` and record failures and seeds; confirm the cause by the injection
named; fix by design; verify 20 of 20 under the same command and record it as
`MEASURED` with the date and core count.

- [ ] 1.1 Write `testing/FR-1294/S1` first in
  `packages/gatehouse/test/gatehouse/gates_beside_test.exs`: the existing S1
  run with a 6 s pause in the held step's end (the injected slowness),
  red on `main` at the 5 s window. Then replace the positive 5 s windows with
  the ceiling of design D2. Verify: the file passes 20 of 20 under load.
  Oracle: S1 fails when `package_repeat` is allowed to start before
  `affected` ends.
- [ ] 1.2 Write `testing/FR-1294/S2` first in
  `packages/gatehouse/test/gatehouse/first_red_test.exs`: the existing
  scenario with the event write delayed 3 s, red on `main` at the fixed 1 s.
  Then make the `late` step poll for the red by design D3. Verify: the file
  passes 20 of 20 under load. Oracle: S2 fails when the event is written
  after `late` ends.
- [ ] 1.3 Write `testing/FR-1294/S3` first in
  `packages/gatehouse/test/gatehouse/tests/live_admission_test.exs`: the
  existing scenario with `recheck: 1_000`, red on `main` at the 250 ms
  window. Then collect admissions by count by design D4. Verify: the file
  passes 20 of 20 under load. Oracle: S3 fails when a sixth lane is admitted.

## 2. Close

- [ ] 2.1 Run `mix precommit`, `openspec validate
  steady-three-load-timed-gatehouse-tests --strict`, `mix
  gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Done when all
  are green.
  {no-behavior: a gate run}
