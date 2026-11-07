## ADDED Requirements

### Requirement: `verification/FR-1105` - id_next reserves the ids it prints for the asking branch

`mix gatehouse.openspec.id_next` SHALL record each id it prints, with
the current branch, the worktree and the time, in a file under the
checkout's common git directory that every worktree shares and nothing
commits, and SHALL NOT print an id reserved there, by its own branch
or another. It SHALL read and write the file under an exclusive lock,
so concurrent calls print distinct ids. A reservation SHALL end when
its id is declared on the base branch or its branch no longer exists.
With `--peek` it SHALL print the next ids and record nothing.

#### Scenario: two worktrees in turn {#verification/FR-1105/S1}
- **GIVEN** a fixture repository with a `verification` spec whose highest id is `verification/FR-010`, and two linked worktrees on branches `a` and `b`
- **WHEN** `id_next verification` runs in `a`, then in `b`, then in `a` again
- **THEN** `a` gets `verification/FR-011`, `b` gets `verification/FR-012`, and `a` then gets `verification/FR-013`

#### Scenario: a reservation ends {#verification/FR-1105/S2}
- **GIVEN** the fixture of S1 after `a` and `b` asked once each
- **WHEN** the worktree of `b` is removed and branch `b` deleted, then `id_next verification` runs in a third worktree on branch `c`
- **THEN** `c` gets `verification/FR-012`, and the reservation file no longer lists `b`

#### Scenario: concurrent calls {#verification/FR-1105/S3}
- **GIVEN** the fixture of S1 with eight worktrees on eight branches
- **WHEN** `id_next verification` runs in all eight at once
- **THEN** the eight printed ids are distinct

#### Scenario: a peek reserves nothing {#verification/FR-1105/S4}
- **GIVEN** the fixture of S1 before any call
- **WHEN** `id_next verification --peek` runs in `a`, then `id_next verification` runs in `b`
- **THEN** both print `verification/FR-011`, and the reservation file lists it for `b` only
