## ADDED Requirements

### Requirement: `coding-loop/FR-1902` - a warm seed holds every env a turn compiles, a dependency's in-tree packages included

The warm seed of a lock key SHALL hold, for the root and for each package
it holds builds of, the dependency apps of `_build/test/lib` and of
`_build/dev/lib` of the checkout it was taken from. The dependency apps
SHALL be those named by a directory of `deps/` and by a directory
`deps/<dep>/apps/<app>` or `deps/<dep>/packages/<app>` holding a
`mix.exs`; the product's own apps SHALL NOT be seeded. The seed build
SHALL run `mix deps.compile` in `dev` at the root and in `test` and `dev`
in each package before it fills the seed. A slot seeded from a whole seed
SHALL compile no dependency app in `test` or in `dev`.

#### Scenario: a slot on a seeded key compiles no dependency in test or in dev {#coding-loop/FR-1902/S1}
- **GIVEN** a whole seed of a key taken from a checkout built in `test` and in `dev`, with a git dependency holding an in-tree package
- **WHEN** a loop takes a slot at that key and its turns compile in `test` and in `dev`
- **THEN** no dependency app is compiled and the in-tree package's app is built in both envs of the slot

#### Scenario: a git dependency's in-tree packages are seeded {#coding-loop/FR-1902/S2}
- **GIVEN** a checkout whose `deps/kit/packages/kit_core` holds a `mix.exs`, and whose `_build/test/lib` and `_build/dev/lib` hold `kit_core`, the product's own apps and its dependencies
- **WHEN** its seed is filled and a slot seeded from it
- **THEN** both envs of the slot hold `kit_core` and the dependencies, and no app of the product

### Requirement: `coding-loop/FR-1903` - a seeded slot's manifests name the slot, and the seed builds at the lowest priority

When a slot is seeded, each absolute path under the seed or under the
checkout the seed was taken from, in the Erlang term files
`_build/<env>/lib/<app>/.mix/compile.*` of the copied apps, SHALL name its
twin under the slot; a path that only shares a prefix with them, and a
file that is no Erlang term, SHALL stay as they are. Every mix command the
seed build runs SHALL run under `nice -n 19`.

#### Scenario: the copied manifests name the slot {#coding-loop/FR-1903/S1}
- **GIVEN** a seed whose app's `compile.erlang` names the checkout's root, its `deps/` and a beam under its `_build`, and a path outside it
- **WHEN** a slot is seeded from it
- **THEN** the slot's manifest names the slot's root, `deps/` and beam, and the outside path is unchanged

#### Scenario: the seed build runs niced {#coding-loop/FR-1903/S2}
- **GIVEN** a landing that moves the lock key of the base
- **WHEN** the watch builds the seed of the new key
- **THEN** each mix command of the build starts as `nice -n 19 mix ...`
