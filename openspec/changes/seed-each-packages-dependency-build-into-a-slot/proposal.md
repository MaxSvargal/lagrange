## Why

Every package under `packages/` is its own Mix project with its own `_build`, sharing the root's `deps/` and `mix.lock`
(`deps_path` and `lockfile` in `packages/lagrange_loop/mix.exs:15-16`). The warm seed of a lock key
(`coding-loop/FR-446`) keeps only the root's `deps/` and the root's `_build/<env>/lib/<dep>`:
`Lagrange.Loop.Warm.fill/4` and `seed_slot/4` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:200-280`) never look
under a package. So the first package test or compile in a new or reseeded slot compiles every dependency of that
package again, in that slot, on the loop host. With 14 Lagrange slots and up to 23 package builds each, the same
dependency builds are compiled over and over, once per slot and package, where one build per lock key would do.

## Evidence

- MEASURED 2026-11-28 on dev1, read only (`ls` of `~/loops/_loop/slots/lagrange-8671cc63/`): the 14 slots hold 0, 0, 0,
  1, 1, 1, 1, 2, 2, 5, 6, 6, 6 and 23 `packages/*/_build` trees. Slot 8's 23 package builds hold 1,247 dependency apps
  under `_build/test/lib` whose names are in the slot's `deps/` (lagrange_admin_kit 115, lagrange_hosting 113,
  lagrange_web_kit 101, lagrange_engine 95 of 104 apps), none of them from the seed.
- MEASURED 2026-11-28 on dev1, read only: the 7 seeds under `~/loops/_loop/warm/` are whole (`COMPLETE`) and hold no
  `packages/` tree; the seed's source, the scratch checkout `~/loops/_loop/warm/.scratch/lagrange`, holds no package
  build either, so copying what the source holds would seed nothing: the seed builder has to build them.
- MEASURED 2026-11-28 by the orchestrator (translated from the brief): lagrange_engine's `_build` in one slot is
  143 MB, and the median Lagrange slot preparation is 834 s (`mix lagrange.loop prepared --days 1`, read only).
- The scratch checkout is cleaned with `git clean -fdx -e /deps -e /_build` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:425`), which keeps only the
  root build, so a package build made there would not survive to the next key.

## What Changes

- **`coding-loop/FR-1600`: a seed keeps each package's dependency builds.** When the watch builds the seed of a key,
  it compiles the dependencies of each package of the scratch checkout (`mix deps.compile` in `packages/<p>`, test
  env, the root's `deps/`), and the seed keeps, per package, the dependency apps of `packages/<p>/_build/<env>/lib`
  with the package's key: the hash `Warm.key/3` gives the lock and the package's own `config/*.exs`, so a package whose
  config configures a dependency has a key of its own. Seeding a slot copies those builds into the slot's
  `packages/<p>/_build/<env>/lib` when the slot's package has the same key, with links repaired as for the root
  (`testing/FR-1175`). A package missing from the seed, failing its build, or at another key builds as now.
- The scratch keeps `_build/` trees at every depth between keys, so the next key compiles only what moved.

## Non-Goals

- Sharing one package's dependency build with another package, or the root's with a package
  (`Ops.Lanes.seed_builds/2` does that for lane seats, with rules for optional dependencies the loop does not need).
- Seeding a package's path dependencies (other packages): their builds hold the source path and compile again.
- Changing when a seed is built, the pool or the pruning of `coding-loop/FR-446`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1600`.

## Metric

- Dependency apps a package's first `mix compile` builds in a slot seeded at its key: 0 (every one of them on
  2026-11-28; 1,247 in slot 8).

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/warm.ex`: `fill/4`, `seed_slot/4`, the scratch build and clean.
- Tests in `packages/lagrange_loop/test/lagrange/loop/warm_package_seed_test.exs`. Package `lagrange_loop`. No app,
  resource or new module.
