## Why

On 178 each Lagrange pin bump (about 10 a day) makes a new warm key (`coding-loop/FR-446`, `Warm.key/3` hashes the whole `mix.lock`). The builder then compiles `ash`, `db_connection` and every hex dependency again in `_loop/warm/.scratch/<repo>` for `test` and `dev`: on 2026-12-11 `_build/test/lib/ash/ebin` in `.scratch/resher` was rebuilt at 09:05 while `deps/ash` was unchanged since 2026-12-07. Three `.lock.stale-*` files of one key (22:35, 22:46, 22:58 on 2026-12-10) show builders dying and starting over. No event records the build's cost (`coding-loop/FR-451` covers slot takes only).

The cause is Mix, read in Elixir 1.20.4: a dependency inherits its parent's config files (`Mix.Dep`, `inherit_parent_config_files: true`), among them the lock manifest `_build/<env>/.mix/compile.lock` that the `deps.*` tasks touch. So a `mix deps.compile` with no names, which `Warm.from_commit/5` runs for `dev` and in every package (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:591-626`), compiles every dependency from scratch after any lock change. `mix deps.loadpaths` compiles only the dependencies whose status is not ok: a changed lock entry or a missing build. `FR-446` says a new key builds a new seed, not from what.

## What Changes

- **`coding-loop/FR-446` (modified): a new key's seed starts from the newest whole seed.**
  - The scratch checkout keeps `_build/SEED` naming the seed it matches. A scratch without it (lost, or left by a builder that died) is first filled from the newest whole seed it built (`Warm.seed_slot/4` with `scratch: true`: every package's apps, files copied, not linked, so a fetch cannot change the old seed).
  - The seed writes `CONFIGS`, a digest of the config files that configure a locked dependency. When the new commit's digest equals the starting seed's, the builder runs `mix deps.loadpaths`, else `mix deps.compile` as before.
  - One build per scratch checkout at a time (`<scratch>.lock`), as the key lock already does per key.
  - The build records one `prepared` event, `source` `seed_build`, with `wall_ms`, `cpu_ms`, the key, the key it started from, the packages built and the packages that failed (`coding-loop/FR-1633`, approved).

## Non-Goals

- A key that ignores the Lagrange pin: the seed must still match the lock a slot holds.
- Killing or detaching the builder from the watch's BEAM. `put-the-watch-checkout-back-on-its-base` removes the repeated exit 75 that killed it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-446` (modified, scenario `coding-loop/FR-446/S4` added).

## Metric

| Item | Baseline (178, 2026-12-11) | Target |
|---|---|---|
| Hex dependencies compiled again per Lagrange pin bump | all, for `test` and `dev`, in the root and each package | those whose lock entry changed |
| Seed builds with a recorded wall and CPU time | 0 | every build |

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/warm.ex`, `packages/lagrange_loop/lib/lagrange/loop/prepared.ex`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/warm_package_seed_cost_test.exs` (new), `packages/lagrange_loop/test/lagrange/loop/warm_package_seed_test.exs` (its stub `mix` answers `deps.loadpaths`).
