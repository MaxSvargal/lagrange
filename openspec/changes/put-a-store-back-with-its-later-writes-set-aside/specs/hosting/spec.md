## ADDED Requirements

### Requirement: `hosting/FR-1957` - a store's chosen tables rewind to a snapshot

`Lagrange.Hosting.StoreSnapshots.rewind/2` SHALL put the named tables of
a store back to a completed snapshot and leave every other table as it
was. It SHALL return each row inserted, updated or deleted in those
tables since the snapshot, with its primary key and its values before
and after. A failure SHALL leave the live store unchanged.

#### Scenario: inserts, updates and deletes come back {#hosting/FR-1957/S1}
- **GIVEN** a snapshot of a store with rows `a` and `b` in `task`, after which `a` was updated, `b` deleted and `c` inserted
- **WHEN** `rewind/2` runs with `tables: ["task"]`
- **THEN** `task` holds `a` and `b` as in the snapshot, and the changes are `a` `:update`, `b` `:delete` and `c` `:insert`, each with before and after

#### Scenario: tables not named stay {#hosting/FR-1957/S2}
- **GIVEN** the same store with a row added to `oban_jobs` after the snapshot
- **WHEN** `rewind/2` runs with `tables: ["task"]`
- **THEN** `oban_jobs` keeps that row

#### Scenario: a failure changes nothing {#hosting/FR-1957/S3}
- **GIVEN** a snapshot whose file no longer matches its recorded SHA-256
- **WHEN** `rewind/2` runs
- **THEN** it returns an error, the live tables are unchanged and no scratch database remains

### Requirement: `hosting/FR-1958` - an environment's writes are held on every node

`Lagrange.Hosting.WriteHold.hold/2` SHALL record a hold that
`held?/1` answers on every node within 1 second. A second hold of the
same environment SHALL be refused, and a hold past its `expires_at`
SHALL count as released.

#### Scenario: a hold is seen on another node {#hosting/FR-1958/S1}
- **GIVEN** a hold taken through the platform repo
- **WHEN** another process with an empty cache asks `held?/1`
- **THEN** it answers `true`

#### Scenario: a second hold is refused and an expired one is not {#hosting/FR-1958/S2}
- **GIVEN** a held environment
- **WHEN** `hold/2` is called again
- **THEN** it answers `{:error, :held}`, and after `expires_at` a new hold succeeds

### Requirement: `hosting/FR-1959` - a rewind runs held and outside a transaction

`rewind/2` SHALL refuse with `{:error, :not_held}` unless its `hold:`
environment is held, and with `{:error, :in_transaction}` when called
inside a transaction of the platform repo.

#### Scenario: a rewind inside a transaction is refused {#hosting/FR-1959/S1}
- **GIVEN** a held environment
- **WHEN** `rewind/2` is called inside `Repo.transaction/1`
- **THEN** it answers `{:error, :in_transaction}` and nothing is restored
