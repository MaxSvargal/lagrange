## ADDED Requirements

### Requirement: `testing/FR-1326` - one command warms a worktree's build

`mix gatehouse.worktree.warm [DIR] [--from SIBLING]` SHALL create or
refresh the `deps/` and `_build/` of the worktree `DIR` (default the
current one) from the sibling worktree or main checkout `SIBLING` when its
`mix.lock` is byte-equal to `DIR`'s, repair the links of `_build/*/lib/*/`
so each resolves in `DIR`, run `mix deps.compile DEP --force` for each
native dependency whose built artifact is missing and for no other, and
write the once-per-lock stamp, so no step of the prepare or the gates
compiles a dependency again. With a `mix.lock` that differs it SHALL fetch
and compile as a cold preparation does and say so. It SHALL change no
tracked file and no git state of `DIR`, and run again with nothing changed
it SHALL copy nothing.

#### Scenario: a lock-equal sibling is copied whole {#testing/FR-1326/S1}
- **GIVEN** a sibling with a built `_build/` and a `deps/` whose native dependency holds its shared object, and a new worktree with the same `mix.lock`
- **WHEN** `mix gatehouse.worktree.warm DIR --from SIBLING` runs
- **THEN** `DIR` holds both trees, each `_build/*/lib/*/` link resolves in `DIR`, no `deps.compile` ran, and the stamp is written

#### Scenario: a missing artifact is built, alone {#testing/FR-1326/S2}
- **GIVEN** a sibling whose `deps/` has two native dependencies, one without its shared object
- **WHEN** the warm command runs with a `mix` stub that records its arguments
- **THEN** the stub ran `deps.compile` for that dependency only, and the check passes afterwards

#### Scenario: a different lock falls back to a cold preparation {#testing/FR-1326/S3}
- **GIVEN** a sibling whose `mix.lock` differs from `DIR`'s
- **WHEN** the warm command runs
- **THEN** it says on stderr that the locks differ, copies no `_build/`, and runs `deps.get` and the compile through the stub

#### Scenario: a refresh is idempotent and touches no source {#testing/FR-1326/S4}
- **GIVEN** a worktree warmed by S1 with an uncommitted source edit
- **WHEN** the command runs again
- **THEN** it copies nothing, the edit and `git status` are unchanged, and it exits 0

#### Scenario: a directory that is not a worktree is refused {#testing/FR-1326/S5}
- **WHEN** `DIR` is not a worktree of the repository, or the source has no `_build/`
- **THEN** the command exits 1 naming `DIR` or the source and changes nothing

### Requirement: `testing/FR-1327` - a missing dependency artifact is refused within seconds

`mix gatehouse.worktree.check [DIR]` SHALL read, with no `mix` started and
no file content read, each link under `_build/*/lib/*/` and the `priv/`
of each native dependency (one whose sources hold `c_src`, a `Makefile` or
a `priv/native` directory), and exit 1 naming each dependency and its fix
when a `_build/*/lib/*/` link whose target is under a `deps/` directory is
missing, or a native dependency has a `priv/` that holds no file at all, in
`deps/<dep>` and in each build's `priv/`. `Ops.Starter.check/2` SHALL run the same check before it generates the
starter and raise with its findings, so the failure does not wait for the
starter's compile.

#### Scenario: a warm tree passes {#testing/FR-1327/S1}
- **GIVEN** a tree whose links resolve and whose native dependency holds its shared object
- **WHEN** the check runs
- **THEN** it exits 0 and prints nothing

#### Scenario: a dangling priv link names the dependency {#testing/FR-1327/S2}
- **GIVEN** a `_build/test/lib/picosat_elixir/priv` link into a `deps/picosat_elixir/priv` that does not exist
- **WHEN** the check runs
- **THEN** it exits 1 and its output names `picosat_elixir` and `mix gatehouse.worktree.warm`

#### Scenario: a native dependency with no shared object {#testing/FR-1327/S3}
- **GIVEN** `deps/brotli` holds `c_src/` and an empty `priv/`
- **WHEN** the check runs
- **THEN** it exits 1 and its output names `brotli` and `mix deps.compile brotli --force`

#### Scenario: the check starts nothing {#testing/FR-1327/S4}
- **GIVEN** a `mix` on the path that fails when run
- **WHEN** the check runs over a tree of 300 dependencies
- **THEN** that `mix` never ran

#### Scenario: the starter refuses before it generates {#testing/FR-1327/S5}
- **GIVEN** a tree the check refuses
- **WHEN** `Ops.Starter.check/2` runs
- **THEN** it raises with the check's findings and `tmp/starter` is not generated
