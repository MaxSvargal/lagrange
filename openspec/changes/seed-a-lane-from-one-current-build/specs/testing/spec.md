## ADDED Requirements

### Requirement: `testing/FR-9177` - a lane is seeded from a current build of its sibling

Before `gatehouse.lane.new` copies a lock-equal sibling's build into a new lane (`testing/FR-1326`), it SHALL bring that sibling's test build current once when an app of it has no `compile.elixir_scm` manifest, by `mix deps.loadpaths` in the sibling with `MIX_ENV=test` under Mix's build lock, so lanes made at once compile the stale dependencies once instead of each lane compiling all of them. That run SHALL be bounded by the bounded runner's hang bound; when it fails or ends at the bound, the lane SHALL be seeded from the build as it is, and a note on stderr SHALL name the process Mix reported holding the lock.

#### Scenario: a stale sibling build is brought current there once {#testing/FR-9177/S1}
- **GIVEN** a sibling whose test build of `app` holds no `compile.elixir_scm`
- **WHEN** a lane is warmed from it, and warmed again
- **THEN** `mix deps.loadpaths` ran once in the sibling with `MIX_ENV=test`, the lane holds the manifest it wrote, and the second warm ran no mix

#### Scenario: a wait on the sibling's build lock ends at the bound and names the holder {#testing/FR-9177/S2}
- **GIVEN** a stale sibling whose `mix` prints "Waiting for lock on the build directory (held by process 4242)" and then waits without output
- **WHEN** a lane is warmed from it with a hang bound of one second
- **THEN** the warm returns within seconds with the build copied, and stderr names process 4242

### Requirement: `testing/FR-9178` - no account's own build root is cloned into a lane

Cloning a checkout's `_build` into a lane SHALL leave out each `_build/as-USER` directory, the build root of one account's turns (`deployment/FR-494`), at the top level and in each package.

#### Scenario: a clone leaves out each account's own build root {#testing/FR-9178/S1}
- **GIVEN** a checkout with `_build/test`, `_build/as-dev2bel` and `_build/gatehouse_prepared`
- **WHEN** its build is cloned into a lane
- **THEN** the lane's `_build` holds `test` and `gatehouse_prepared` only
