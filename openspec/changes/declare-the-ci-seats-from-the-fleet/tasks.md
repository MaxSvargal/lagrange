## 1. Seats from the fleet (`testing/FR-2075`)

- [ ] 1.1 Write `testing/FR-2075/S1` and `S2` in `packages/gatehouse/test/gatehouse/ci_seat_test.exs`; then derive the seats from the fleet's check hosts in `Gatehouse.HeavyRun.Remote`, refuse an unlisted host and report a seat whose dependency fetch fails as unfit. {tokens: 40000}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex -- return the `ci: [seats:]` list as written.
  Caught-by: packages/gatehouse/test/gatehouse/ci_seat_test.exs -- `testing/FR-2075/S1` (dev1 stays a seat) and `testing/FR-2075/S2`.
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/ci_seat_test.exs` green.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate declare-the-ci-seats-from-the-fleet --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000}
