## 1. The eviction floor (`sandbox/FR-325`, `sandbox/FR-329`, `sandbox/FR-336`)

- [x] 1.1 Write `sandbox/FR-329/S4`, `sandbox/FR-325/S3`, `S4` and `sandbox/FR-336/S3` first in `packages/lagrange_hosting/test/lagrange/hosting/beam/pressure_eviction_test.exs`, with both idle windows at 0: five always-running sites requested round-robin through `ColdStartWorker` and `AwaitCapacity` on a gateway with room for three, for four rounds. Then add `:evict_floor_ms` (5 minutes, `LAGRANGE_EVICT_FLOOR_MS`) to `Lagrange.Hosting.Beam.Eviction` and the hosting extension, the window used being the larger of the configured one and the floor (design D1, D2). {tokens: 60000}
  Verify: `cd packages/lagrange_hosting && mix test test/lagrange/hosting/beam/pressure_eviction_test.exs --max-cases 4` passes 23 tests; on the base 4 of them fail (S3 of FR-325 twice, S4 of FR-329, S3 of FR-336) (a site evicted 77 ms after its start).
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/beam/eviction.ex -- the floor left out of `production_idle_ms/0`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/pressure_eviction_test.exs -- sandbox/FR-329/S4, sandbox/FR-336/S3, sandbox/FR-325/S3 (3 red)

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000} {no-behavior: gate runs; no logic}
