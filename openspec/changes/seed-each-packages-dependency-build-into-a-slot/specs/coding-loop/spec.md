## ADDED Requirements

### Requirement: `coding-loop/FR-1600` - a warm seed keeps each package's dependency builds

When the watch builds the seed of a lock key (`coding-loop/FR-446`), it SHALL run `mix deps.compile` in the test env in
each package directory (`packages/<p>` or `apps/<p>` holding a `mix.exs`) of the scratch checkout, with the root's
`deps/` as `MIX_DEPS_PATH` when the package has none of its own, and SHALL keep every `_build/` tree of the scratch
from one key to the next. The seed SHALL hold, for each package of its source with a `_build/<env>/lib`, the apps there
whose names are in the source's `deps/`, and a `KEY` file holding the package's key: `Warm.key/3` of the package's
lock (its own `mix.lock`, else the root's) and the package's `config/*.exs`, so a package whose config configures a
locked dependency has a key of its own. Seeding a slot SHALL copy those apps into the slot's
`<package>/_build/<env>/lib` when the slot holds that package at the same key, with each link pointed into the slot as
in `testing/FR-1175`. A package the seed does not hold, whose build failed, or whose key differs SHALL be left as it
is and build as before.

#### Scenario: a seeded package compiles no dependency {#coding-loop/FR-1600/S1}
- **GIVEN** a seed built from a source whose package `packages/pkg` holds the build of the locked `dep_a`
- **WHEN** a new slot is seeded from it and `mix compile` runs in `packages/pkg`
- **THEN** the slot's `packages/pkg/_build/test/lib/dep_a` is the seed's copy, its links resolve inside the slot, and the compile builds no dependency, where the base builds `dep_a`

#### Scenario: a package at another key or absent builds as before {#coding-loop/FR-1600/S2}
- **GIVEN** the seed of S1, and a slot whose `packages/pkg/config/config.exs` configures `dep_a` otherwise and which holds a package `packages/other` the seed does not hold
- **WHEN** the slot is seeded
- **THEN** neither package gets a seeded build and each compile builds `dep_a`, while the root's dependency builds are seeded

#### Scenario: the watch builds each package's dependencies into the seed {#coding-loop/FR-1600/S3}
- **GIVEN** a base with a package `packages/pkg` and a watch tick that builds the seed of its new key
- **WHEN** the seed is built
- **THEN** `mix deps.compile` ran in the scratch's `packages/pkg` with `MIX_DEPS_PATH` the scratch's `deps/`, the seed holds `packages/pkg/_build/test/lib/dep_a` and `packages/pkg/KEY`, and a package whose `deps.compile` fails is absent from a seed that is still whole
