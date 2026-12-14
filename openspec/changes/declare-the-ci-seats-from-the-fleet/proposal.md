## Why

The check seats a gate run is sent to (`Gatehouse.HeavyRun.Remote.ci_seats/1` (`lagrange@ffd5fccc88:packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:58`), `ci: [seats: ...]` of a repository's `.gatehouse.exs`, `testing/FR-1456`) are a hand-kept list. On 2026-12-09 the list named dev1 (130.17.17.61, a host of another project that must not be a seat or hand-back host, `standing-permissions` item 19) and lacked the 217 seat. The 178 seat cannot fetch the products' deps from GitHub, so a run sent there failed on deps, not on code.

## Evidence

- 2026-12-09: `ci_seats` listed dev1 and lacked 217; 178 could not fetch deps from GitHub. Code: `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:58`.

## What Changes

- **`testing/FR-2075`: the CI seats are the fleet's check hosts.** When a fleet file declares the repository's hosts, `Remote.ci_seats/1` derives its seats from the hosts with role `:check` and the `prepush` rows, in the fleet's order, and a `ci: [seats:]` entry names only an override. A seat on a host the fleet does not list is refused with a line naming the host. A seat whose host cannot fetch the repository's dependencies (its `mix.lock` fetch from the mirror or GitHub fails) is reported by the seat check as unfit before a run is sent there.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-2075` (added), beside `testing/FR-1456` (check-host-first seats).

## Non-Goals

- Choosing among fit seats (`route-heavy-runs-to-the-seat-that-finishes-first`).
- Giving a host access to GitHub: the host role decides how deps arrive (`lagrange-hex-deps-get`, `lagrange-deps-refresh`).

## Metric

- Gate runs sent to a seat that cannot fetch deps or to a host outside the fleet: at least 2 on 2026-12-09; target 0.

## Impact

- `packages/gatehouse`: `Gatehouse.HeavyRun.Remote`; `packages/lagrange_host`: `LagrangeHost.Fleet` seat derivation (`host_fleet_seats_test.exs`).
- Test: `packages/gatehouse/test/gatehouse/ci_seat_test.exs`.
