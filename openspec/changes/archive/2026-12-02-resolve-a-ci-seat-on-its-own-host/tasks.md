## 1. Seats

- [x] 1.1 Write `testing/FR-1650/S1` and `testing/FR-1651/S1` first beside `packages/gatehouse/test/gatehouse/heavy_route_test.exs`; both red on the base. Then apply the `this_machine/0` reject in `ci_configured/1` and drop an unresolved host with one line. Verify both and the existing heavy route tests. Oracle: removing the reject from `ci_configured/1` makes S1 ask `127.0.0.1`. Verify line: `testing/FR-1650/S1`, `testing/FR-1651/S1` pass in `packages/gatehouse/test/gatehouse/ci_seat_test.exs`. {after: none} {tokens: 60000}

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate resolve-a-ci-seat-on-its-own-host --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.1} {tokens: 10000}
