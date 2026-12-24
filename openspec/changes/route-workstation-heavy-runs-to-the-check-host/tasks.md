## 1. Install

- [ ] 1.1 Write `testing/FR-1540/S1` and `S2` first in `packages/gatehouse/test/gatehouse/seat_fleet_test.exs` with the seat runner override; red on the base, which writes no seats. Then add the fleet step of design D1 to `Gatehouse.Seat.install/2` and its line to `mix gatehouse.seat.install`. Oracle: replacing the file instead of merging drops `mine` and fails S2. {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/seat_fleet_test.exs` green.

## 2. Route and verdict

- [ ] 2.1 Write `testing/FR-1513/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_workstation_route_test.exs` with stubbed seat reports and a load file; they grade the existing route with a seat listed. Oracle: a route that ignores the over-ceiling local seat keeps S1 local. {tokens: 20000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_workstation_route_test.exs` green.
- [ ] 2.2 Write `testing/FR-1514/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_remote_verdict_test.exs`; S1 is red on the base. Then record the verdict in `Remote.run/2` (design D3). Oracle: recording on status 255 fails S2. {tokens: 25000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_remote_verdict_test.exs` green.

## 3. Gates and the real host

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate route-workstation-heavy-runs-to-the-check-host --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
- [ ] 3.2 {person: person/001-after-3-1-run-mix-gatehouse.md} After 3.1, run `mix gatehouse.seat.install`, then a prepush while the Mac is loaded; record MEASURED in `docs/agents/measurements.md`: route line, seat, wall time. Verify the row names the seat the route line chose. {no-behavior: a measurement; the logic is graded by 1.1 to 2.2} {tier: standard}
