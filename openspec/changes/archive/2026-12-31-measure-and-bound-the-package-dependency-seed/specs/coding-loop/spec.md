## ADDED Requirements

### Requirement: `coding-loop/FR-1633` - the package seed is measured, bounded in bytes and names what it left out

The watch SHALL run each package's `mix deps.compile` of a seed build under `nice -n 19` and SHALL record one `prepared` event (`coding-loop/FR-451`) with `source` `seed_build`, the build's `wall_ms` and `cpu_ms` and the number of packages built. The seed's `COMPLETE` SHALL name the seed's total bytes. After building, the prune SHALL also drop the oldest keys not live while the bytes of all seeds exceed the pool's byte bound, and SHALL NOT drop a live key or the newest key. A package whose `mix deps.compile` fails SHALL be named in the seed's `COMPLETE` and in one line of the watch log, and the seed SHALL stay whole.

#### Scenario: the seed build is recorded {#coding-loop/FR-1633/S1}
- **GIVEN** a base with two packages and a watch tick that builds the seed of its new key with a stub `mix`
- **WHEN** the seed is built
- **THEN** each package's `mix deps.compile` ran under `nice -n 19` and one `prepared` event with `source` `seed_build`, a `wall_ms`, a `cpu_ms` and `packages` 2 is stored

#### Scenario: the byte bound drops the oldest key {#coding-loop/FR-1633/S2}
- **GIVEN** three whole seeds of 40 MB each, one of them live, and a byte bound of 100 MB
- **WHEN** the prune runs
- **THEN** the oldest seed that is not live is dropped, the live seed and the newest seed stay, and a bound below the newest seed's size drops no key

#### Scenario: a failed package is named {#coding-loop/FR-1633/S3}
- **GIVEN** a stub `mix` whose `deps.compile` fails in `packages/bad`
- **WHEN** the seed is built
- **THEN** `COMPLETE` names `packages/bad` as failed, the watch log holds one line naming it, the seed is still whole and the other package's build is in it

| Item | Baseline | Target |
|---|---|---|
| Seed builds with a recorded wall and CPU time (2026-11-28) | 0 | every build |
| Failed package builds named | 0 | every one |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/warm.ex`, `prepared.ex`, `watch.ex`.
