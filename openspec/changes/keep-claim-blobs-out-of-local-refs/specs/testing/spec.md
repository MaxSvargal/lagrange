## ADDED Requirements

### Requirement: `testing/FR-1557` - the preflight finds refs that point at blobs and names the command that removes them

`Gatehouse.Preflight` SHALL run a `refs` check beside its others
(`testing/FR-1236`). It SHALL read every ref once and report as a gap each
ref under `refs/heads/` or `refs/remotes/` whose object is a blob or a tree,
and each ref under `refs/claims/` or `refs/ids/`. The gap SHALL read
`N stray refs point at blobs or trees (first three, ...)` and its fix SHALL be
the one command `git for-each-ref --format='delete %(refname)' PREFIX... |
git update-ref --stdin` over the prefixes found. The check SHALL change no
ref. A ref under `refs/tags/` SHALL not count. With `preflight: [refs: false]`
in `.gatehouse.exs` the check SHALL end `skipped` and say so.

#### Scenario: claim blobs fetched into remotes {#testing/FR-1557/S1}
- **GIVEN** a clone with `refs/remotes/claims/a` and `refs/remotes/claims/b` pointing at blobs
- **WHEN** the preflight runs
- **THEN** it reports one gap naming 2 stray refs and the delete command over `refs/remotes/claims`, no step runs, and the two refs still exist

#### Scenario: the command clears the gap {#testing/FR-1557/S2}
- **GIVEN** the clone of S1 after the named command ran
- **WHEN** the preflight runs again
- **THEN** it reports no refs gap and `git gc` prints no `is a blob, not a commit` line

#### Scenario: a tag on a blob and a commit branch are left alone {#testing/FR-1557/S3}
- **GIVEN** a clone with a lightweight tag on a blob and a branch on a commit
- **WHEN** the preflight runs
- **THEN** it reports no refs gap

#### Scenario: a product turns the check off {#testing/FR-1557/S4}
- **GIVEN** the clone of S1 and `preflight: [refs: false]`
- **WHEN** the preflight runs
- **THEN** the `refs` check ends `skipped` with that setting named and no gap is reported
