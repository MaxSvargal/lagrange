## ADDED Requirements

### Requirement: `testing/FR-1751` - a build library the lock no longer names is dropped

`mix gatehouse.worktree.warm` SHALL remove each `_build/<env>/lib/<name>` whose name is neither a package in the worktree's `mix.lock` nor an application of the project or of its path dependencies, before it checks the build, and print one line per library it removes. `Gatehouse.OpenSpec.Warm.check/1` SHALL NOT report such a library as dangling or unbuilt.

#### Scenario: a dropped dependency's build is removed {#testing/FR-1751/S1}

- **GIVEN** a worktree whose `_build/test/lib/gone` holds a `src` link into a missing `deps/gone`, and whose `mix.lock` does not name `gone`
- **WHEN** `mix gatehouse.worktree.warm DIR --from SIBLING` runs
- **THEN** `_build/test/lib/gone` no longer exists, one printed line names `gone`, and the command exits 0 with the worktree warm

#### Scenario: the check skips a library the lock does not name {#testing/FR-1751/S2}

- **GIVEN** the same worktree before any warm
- **WHEN** `Gatehouse.OpenSpec.Warm.check/1` reads it
- **THEN** it returns no finding for `gone`

#### Scenario: a locked or project library is kept {#testing/FR-1751/S3}

- **GIVEN** a dangling `_build/test/lib/<name>` for a package the lock names, and a `_build/test/lib/<app>` for a path dependency
- **WHEN** the warm runs
- **THEN** neither directory is removed, and the locked package's dangling link is still reported and rebuilt as `testing/FR-1326` requires
