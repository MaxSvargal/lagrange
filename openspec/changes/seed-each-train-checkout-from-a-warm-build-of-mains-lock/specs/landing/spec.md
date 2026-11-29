## ADDED Requirements

### Requirement: `coding-loop/FR-951` - a train's checkout starts from a warm build at the base's lock

A train SHALL seed its worktree's `deps/` and the `dev` and `test` envs of its `_build` from the warm clone of `coding-loop/FR-548`, keyed like `coding-loop/FR-446`, whose lock key matches the base's current `mix.lock`, relocated to the worktree, before its cheap check, and SHALL run its cheap check, rehearsal set, approvals and the lander-side `openspec.check` in that worktree. When no seed matches the base's lock the train SHALL first refresh that clone for that lock, one writer at a time, and SHALL NOT seed from a build of another lock. `deps.get` SHALL run only when the train's merged `mix.lock` differs from the seed's. The train's event line SHALL name, for each step that compiled, its compile seconds and the number of files compiled.

#### Scenario: a train with an unchanged lock compiles only the lanes' files {#coding-loop/FR-951/S1}
- **GIVEN** a warm seed at the base's lock and a train whose lanes change two source files and no `mix.lock`
- **WHEN** the train runs its cheap check and its approvals
- **THEN** no `deps.get` runs, the cheap check compiles at most the two changed files and their dependents, and the approvals compile nothing more

#### Scenario: a stale seed is refreshed, not used {#coding-loop/FR-951/S2}
- **GIVEN** a warm seed whose lock key differs from the base's `mix.lock`
- **WHEN** a train forms
- **THEN** the warm clone is refreshed for the base's lock before the train seeds from it, and the event line says the seed was refreshed

#### Scenario: a lane that moves the lock runs deps.get once {#coding-loop/FR-951/S3}
- **GIVEN** a warm seed at the base's lock and a train whose merged `mix.lock` bumps one dependency
- **WHEN** the train runs its cheap check
- **THEN** `deps.get` runs once in the train worktree and the event line names the compile seconds and files of the cheap check

#### Scenario: two trains refreshing at once do not both build {#coding-loop/FR-951/S4}
- **GIVEN** no seed for the base's lock and two trains of two repositories sharing the warm store forming at once for that lock
- **WHEN** both ask for the seed
- **THEN** one builds it under the lock file and the other waits and seeds from the finished build
